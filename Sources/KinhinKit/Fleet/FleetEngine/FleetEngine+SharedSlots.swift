import Foundation

// FleetEngine — the fleet's side of the instance limits it shares with tasks (`InstanceLedger`): Apple's two macOS
// VMs and this Mac's capacity. The fleet records each Tart VM and Apple container it has, asks before it creates one,
// and gives an idle one up to a task that is waiting.
extension FleetEngine {
    /// What one pass's admissions share.
    struct SharedSlotPass {
        /// Running Tart VMs; nil when `tart list` failed.
        var running: [TaskSlotOccupant]?
        var macOSImages: [String: Bool] = [:]
        /// Instances asked for so far that keep a place in line when refused.
        var ticketed = 0
    }

    private func holdsSlot(_ record: VMRecord) -> Bool {
        let runtime = record.runtimeID ?? Capacity.primaryRuntime(of: config)
        return runtime == .tart || runtime == .appleContainer
    }

    private func isMacOS(_ record: VMRecord, cache: inout [String: Bool]) async -> Bool {
        guard (record.runtimeID ?? Capacity.primaryRuntime(of: config)) == .tart else { return false }
        let image = record.image ?? config.image
        if let known = cache[image] { return known }
        let answer = await isMacOSGuest(image)
        cache[image] = answer
        return answer
    }

    /// Keeps the ledger in step with the store: every instance the fleet has is recorded, including ones recovered
    /// after a restart, and records of instances it no longer has are dropped.
    func syncInstanceRecords() async {
        guard let ledger = instanceLedger else { return }
        let held = Set(ledger.heldNames().filter { InstanceNaming.isOurs($0) })
        var cache: [String: Bool] = [:]
        for record in store.all where holdsSlot(record) && !held.contains(record.id) {
            let entry = InstanceLedger.Entry(
                name: record.id, runtime: record.runtimeID ?? Capacity.primaryRuntime(of: config),
                isMacOS: await isMacOS(record, cache: &cache), since: record.createdAt)
            bestEffort("engine", "recording \(record.id)") { try ledger.hold(entry) }
        }
        // Read again: instances may have come or gone while their guests were asked about.
        let ids = Set(store.all.map(\.id))
        for name in held where !ids.contains(name) { ledger.release(name) }
        // Records a previous process left for instances that are gone from the store.
        bestEffort("engine", "dropping old instance records") {
            for entry in try ledger.takeOverDead(matching: { InstanceNaming.isOurs($0.name) && !ids.contains($0.name) })
            {
                ledger.release(entry.name)
            }
        }
    }

    /// Running Tart VMs, kinhin's or not. Names the ledger knows are not asked about.
    private func runningTartVMs() async -> [TaskSlotOccupant]? {
        guard let ledger = instanceLedger else { return nil }
        do {
            let vms = try await tart.list().filter { $0.status.lowercased() == "running" }
            let known = Set(try ledger.live().map(\.name))
            var occupants: [TaskSlotOccupant] = []
            for vm in vms {
                var macOS = true  // replaced by its record's
                if !known.contains(vm.name) { macOS = await isMacOSGuest(vm.name) }
                occupants.append(TaskSlotOccupant(name: vm.name, isMacOS: macOS))
            }
            return occupants
        } catch {
            Log.warn("engine", "could not count the running VMs: \(error.localizedDescription)")
            return nil
        }
    }

    func sharedSlotPass(for slots: [ScalePlan.Slot]) async -> SharedSlotPass {
        guard instanceLedger != nil, slots.contains(where: { $0.runtime == .tart && $0.claim == nil }) else {
            return SharedSlotPass(running: [])
        }
        return SharedSlotPass(running: await runningTartVMs())
    }

    /// Whether `record`'s instance may be created now, recording it if so. With `queueing`, a refused instance keeps a
    /// place in line, which tasks that come later wait behind. A later pass asks again: nothing waits here.
    func admitToSharedSlots(_ record: VMRecord, queueing: Bool, pass: inout SharedSlotPass) async -> Bool {
        guard let ledger = instanceLedger, holdsSlot(record) else { return true }
        let runtime = record.runtimeID ?? Capacity.primaryRuntime(of: config)
        // A failed `tart list` never reads as an empty Mac.
        guard runtime != .tart || pass.running != nil else { return false }
        let limits = TaskSlotLimits(
            total: capacity.maxConcurrent, isMacOS: await isMacOS(record, cache: &pass.macOSImages),
            totalOnlyWithTasks: true)
        // A drain may have begun during the await above; checked before the ledger records anything.
        guard !runState.withLock({ $0.draining }) else { return false }
        var ticket: String?
        if queueing {
            ticket = "\(InstanceLedger.fleetTicketPrefix)\(pass.ticketed)"
            pass.ticketed += 1
        }
        do {
            let entry = InstanceLedger.Entry(
                name: record.id, runtime: runtime, isMacOS: limits.isMacOS, since: record.createdAt)
            guard
                let blockage = try ledger.admit(
                    entry, limits: limits, listed: pass.running ?? [], ticket: ticket)
            else { return true }
            Log.info("engine", "not starting a runner yet: \(TaskInstanceSlots.explanation(of: blockage))")
        } catch {
            Log.warn("engine", "could not check the instance limits: \(error.localizedDescription)")
        }
        return false
    }

    /// When the oldest waiting task cannot start, deletes one idle instance that stands in its way: a warm one first,
    /// else an idle runner the forge confirms is idle. Its replacement then queues behind the task, so persistent and
    /// idle runners cannot keep tasks out for ever. Busy ones are left to finish.
    func yieldToWaitingTask() async {
        // One at a time: a delete under way may already make the room.
        guard let ledger = instanceLedger, !store.all.contains(where: { $0.phase == .deleting }) else { return }
        let blockage: InstanceLedger.Blockage
        do {
            // Without a waiter there is nothing to list.
            guard try ledger.firstWaitingTask(listed: []) != nil, let running = await runningTartVMs(),
                let (_, found) = try ledger.firstWaitingTask(listed: running), let found
            else { return }
            blockage = found
        } catch {
            Log.warn("engine", "could not check for waiting tasks: \(error.localizedDescription)")
            return
        }
        var cache: [String: Bool] = [:]
        let candidates = store.all.filter { holdsSlot($0) && ($0.phase == .warm || $0.phase == .ready) }
            .sorted { ($0.phase == .warm ? 0 : 1, $0.createdAt) < ($1.phase == .warm ? 0 : 1, $1.createdAt) }
        for record in candidates where record.job == nil && record.runningJobs == nil {
            if case .macOS = blockage {
                guard await isMacOS(record, cache: &cache) else { continue }
            }
            if record.phase == .ready {
                guard await confirmIdleForScaleDown(record.id) else { continue }
            }
            Log.info("engine", "deleting idle \(record.id): a task is waiting for its slot")
            scheduleDelete(id: record.id, reason: "making room for a task")
            return
        }
    }
}
