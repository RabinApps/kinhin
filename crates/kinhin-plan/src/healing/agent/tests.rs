//! `HealingAgentTests`, for what is decided. The engine's tests cover how it is carried out.

use super::*;
use crate::healing::{RemediationKind as Kind, SignalKind};

fn policy() -> Policy {
    Policy {
        is_automatic: true,
        reclaim_needs_approval: false,
        max_attempts: 3,
        cooldown: 60.0,
        age_scale: 0.0,
    }
}

fn agent(policy: Policy) -> Agent {
    Agent::new(policy, "spy", Journal::default())
}

fn everything() -> Abilities {
    Abilities {
        ruled_out: BTreeSet::new(),
        installs_docker: true,
        can: |_| true,
    }
}

/// Without Tart's cache, and without the toolchain cache unless `prunes_cache`.
fn disk_rules(prunes_cache: bool) -> Abilities {
    let mut ruled_out = BTreeSet::from([Kind::PruneTartCache]);
    if !prunes_cache {
        ruled_out.insert(Kind::PruneToolchainCache);
    }
    Abilities {
        ruled_out,
        ..everything()
    }
}

/// The ids of all events begin at the same number, so each also shows that a taken one is skipped.
fn at(seconds: f64) -> Moment {
    Moment {
        now: Timestamp::from_unix_seconds(2_000_000.0 + seconds).unwrap(),
        random: u32::MAX,
    }
}

fn gone() -> Signal {
    Signal::new(SignalKind::InstanceGone, "gone").about("kinhin-1-a")
}

fn disk() -> Signal {
    Signal::new(SignalKind::DiskPressure, "full")
}

fn queue() -> Signal {
    Signal::new(SignalKind::QueueUnreadable, "503").about("gitea")
}

/// One pass over a single problem.
fn pass(agent: &mut Agent, signal: &Signal, abilities: &Abilities, seconds: f64) -> Step {
    agent.settle(std::slice::from_ref(signal), at(seconds).now);
    agent.consider(signal, abilities, at(seconds))
}

fn parts(step: Step) -> (Option<Order>, Option<Question>) {
    match step {
        Step::Run(order) => (Some(order), None),
        Step::Ask(question) => (None, Some(question)),
        Step::Wait => (None, None),
    }
}

/// A pass that has to carry something out, which then ends like that.
fn run(agent: &mut Agent, signal: &Signal, abilities: &Abilities, seconds: f64, ending: Ending) -> Kind {
    let (order, _) = parts(pass(agent, signal, abilities, seconds));
    let order = order.unwrap();
    agent.finish(&order.id, ending, "over", at(seconds).now);
    order.fix.kind
}

fn ask(agent: &mut Agent, signal: &Signal, seconds: f64) -> Question {
    parts(pass(agent, signal, &everything(), seconds)).1.unwrap()
}

fn advice(pick: Option<&str>) -> Advice {
    Advice {
        pick: pick.map(str::to_owned),
        is_confident: true,
        is_self_reported: false,
        explanation: "it flapped".to_owned(),
        model: "small".to_owned(),
    }
}

fn newest(agent: &Agent) -> Event {
    agent.journal().newest_first().remove(0)
}

fn outcomes(agent: &Agent) -> Vec<Outcome> {
    let events = agent.journal().newest_first();
    events.iter().map(|event| event.outcome).collect()
}

#[test]
fn an_automatic_repair_runs_and_is_recorded() {
    let mut agent = agent(policy());
    let step = pass(&mut agent, &gone(), &everything(), 0.0);
    let fix = Remediation::new(Kind::RecycleInstance, Some("kinhin-1-a".to_owned()));
    let id = "h-ffffffff".to_owned();
    assert_eq!(step, Step::Run(Order { id, fix }));
    assert_eq!(newest(&agent).outcome, Outcome::Running);
    assert_eq!(
        pass(&mut agent, &gone(), &everything(), 1.0),
        Step::Wait,
        "it is under way"
    );
    agent.settle(&[], at(2.0).now);
    assert_eq!(newest(&agent).outcome, Outcome::Running, "it reports its own end");
    agent.finish("h-ffffffff", Ending::Succeeded, "recycled", at(3.0).now);
    let event = newest(&agent);
    assert_eq!((event.outcome, event.source), (Outcome::Succeeded, Source::Playbook));
    assert_eq!(event.detail, "recycled");
    agent.finish("h-00000000", Ending::Deferred, "nothing", at(3.0).now);
    assert_eq!(outcomes(&agent), [Outcome::Succeeded]);
}

#[test]
fn without_automatic_repairs_each_one_waits_for_approval() {
    let mut agent = agent(Policy {
        is_automatic: false,
        ..policy()
    });
    assert_eq!(parts(pass(&mut agent, &gone(), &everything(), 0.0)), (None, None));
    let event = newest(&agent);
    assert_eq!(event.outcome, Outcome::Pending);
    assert_eq!(event.detail, "recycle instance kinhin-1-a needs approval: gone");
    assert_eq!(agent.journal().pending(), 1);

    let order = agent.approve(&event.id, at(1.0).now).unwrap();
    assert_eq!((order.id, order.fix.kind), (event.id, Kind::RecycleInstance));
    assert_eq!(newest(&agent).outcome, Outcome::Running);
    assert_eq!(newest(&agent).detail, "approved: recycle instance kinhin-1-a");
}

#[test]
fn the_reclaim_can_need_approval_of_its_own() {
    let mut agent = agent(Policy {
        reclaim_needs_approval: true,
        ..policy()
    });
    let idle = Signal::new(SignalKind::FleetIdle, "idle");
    assert_eq!(pass(&mut agent, &idle, &everything(), 0.0), Step::Wait);
    assert_eq!(newest(&agent).outcome, Outcome::Pending);
    assert_eq!(
        run(&mut agent, &gone(), &everything(), 1.0, Ending::Succeeded),
        Kind::RecycleInstance
    );
}

#[test]
fn what_only_the_user_can_do_is_shown_with_instructions() {
    let mut agent = agent(policy());
    let signal = Signal::new(SignalKind::Credentials, "no token");
    assert_eq!(pass(&mut agent, &signal, &everything(), 0.0), Step::Wait);
    let event = newest(&agent);
    assert_eq!(event.outcome, Outcome::Surfaced);
    assert_eq!(event.detail, "no token — store a new token with `kinhin auth set`");
}

#[test]
fn a_repair_that_fails_is_tried_again_after_its_cooldown_and_then_given_up() {
    let mut agent = agent(Policy {
        max_attempts: 2,
        ..policy()
    });
    let rules = everything();
    run(&mut agent, &gone(), &rules, 0.0, Ending::Failed);
    assert_eq!(newest(&agent).outcome, Outcome::Failed);
    assert_eq!(pass(&mut agent, &gone(), &rules, 10.0), Step::Wait);
    run(&mut agent, &gone(), &rules, 61.0, Ending::Failed);
    for seconds in [200.0, 400.0] {
        assert_eq!(pass(&mut agent, &gone(), &rules, seconds), Step::Wait);
    }
    assert_eq!(outcomes(&agent), [Outcome::Surfaced, Outcome::Failed, Outcome::Failed]);
    assert_eq!(
        newest(&agent).detail,
        "kinhin tried recycle instance kinhin-1-a and the problem remains: gone"
    );
}

#[test]
fn a_repair_that_did_not_help_makes_way_for_the_next() {
    let mut agent = agent(policy());
    let rules = disk_rules(true);
    assert_eq!(
        run(&mut agent, &disk(), &rules, 0.0, Ending::Succeeded),
        Kind::PruneToolchainCache
    );
    assert_eq!(pass(&mut agent, &disk(), &rules, 30.0), Step::Wait, "it may still help");
    assert_eq!(pass(&mut agent, &disk(), &rules, 61.0), Step::Wait);
    let event = newest(&agent);
    assert_eq!(event.outcome, Outcome::Pending);
    assert_eq!(event.remediation.unwrap().kind, Kind::PruneImages);
}

#[test]
fn a_repair_that_was_put_off_costs_no_try() {
    let mut agent = agent(Policy {
        max_attempts: 1,
        ..policy()
    });
    let rules = everything();
    run(&mut agent, &gone(), &rules, 0.0, Ending::Deferred);
    let event = newest(&agent);
    assert_eq!(
        (event.outcome, event.detail.as_str()),
        (Outcome::Expired, "deferred: over")
    );
    assert_eq!(pass(&mut agent, &gone(), &rules, 10.0), Step::Wait);
    run(&mut agent, &gone(), &rules, 61.0, Ending::Succeeded);
}

#[test]
fn a_problem_that_comes_back_starts_over() {
    let mut agent = agent(policy());
    let rules = disk_rules(false);
    pass(&mut agent, &disk(), &rules, 0.0);
    agent.settle(&[], at(1.0).now);
    let event = newest(&agent);
    assert_eq!(event.outcome, Outcome::Resolved);
    assert_eq!(event.detail, "the problem went away");
    pass(&mut agent, &disk(), &rules, 2.0);
    assert_eq!(newest(&agent).outcome, Outcome::Pending);

    let rules = disk_rules(true);
    agent.settle(&[], at(3.0).now);
    for seconds in [4.0, 100.0] {
        run(&mut agent, &disk(), &rules, seconds, Ending::Succeeded);
        agent.settle(&[], at(seconds + 1.0).now);
    }
}

#[test]
fn a_problem_has_to_last_before_anything_is_done() {
    let mut agent = agent(Policy {
        age_scale: 1.0,
        ..policy()
    });
    assert_eq!(pass(&mut agent, &queue(), &everything(), 0.0), Step::Wait);
    assert_eq!(pass(&mut agent, &queue(), &everything(), 119.0), Step::Wait);
    ask(&mut agent, &queue(), 120.0);
}

#[test]
fn a_clock_that_is_put_back_starts_the_age_again() {
    let mut agent = agent(Policy {
        age_scale: 1.0,
        ..policy()
    });
    assert_eq!(pass(&mut agent, &queue(), &everything(), 86_400.0), Step::Wait);
    assert_eq!(pass(&mut agent, &queue(), &everything(), 0.0), Step::Wait);
    ask(&mut agent, &queue(), 120.0);
}

#[test]
fn a_dismissed_problem_is_left_alone_until_it_goes_away() {
    let mut agent = agent(policy());
    let rules = disk_rules(false);
    pass(&mut agent, &disk(), &rules, 0.0);
    let id = newest(&agent).id;
    agent.dismiss(&id, at(1.0).now).unwrap();
    assert_eq!(pass(&mut agent, &disk(), &rules, 600.0), Step::Wait);
    assert_eq!(outcomes(&agent), [Outcome::Dismissed]);
    agent.settle(&[], at(601.0).now);
    pass(&mut agent, &disk(), &rules, 602.0);
    assert_eq!(outcomes(&agent), [Outcome::Pending, Outcome::Dismissed]);
}

#[test]
fn only_what_waits_for_the_user_is_approved_or_dismissed() {
    let mut agent = agent(policy());
    run(&mut agent, &gone(), &everything(), 0.0, Ending::Succeeded);
    let id = newest(&agent).id;
    let now = at(1.0).now;
    let closed = NotOpen::Closed(Outcome::Succeeded);
    assert_eq!(agent.approve("h-0", now), Err(NotOpen::Unknown));
    assert_eq!(agent.dismiss("h-0", now), Err(NotOpen::Unknown));
    assert_eq!(agent.approve(&id, now), Err(closed));
    assert_eq!(agent.dismiss(&id, now), Err(closed));
}

#[test]
fn the_user_is_told_what_this_version_cannot_do() {
    let mut agent = agent(policy());
    let mut rules = disk_rules(true);
    rules.can = |fix| fix.kind == Kind::PruneToolchainCache;
    run(&mut agent, &disk(), &rules, 0.0, Ending::Succeeded);
    assert_eq!(pass(&mut agent, &disk(), &rules, 61.0), Step::Wait);
    assert_eq!(
        newest(&agent).detail,
        "kinhin tried prune the toolchain cache and the problem remains: full (this version of kinhin cannot prune \
         unused images yet)"
    );
}

#[test]
fn the_advisor_chooses_a_repair_the_rules_allow() {
    let mut agent = agent(policy());
    let question = ask(&mut agent, &queue(), 0.0);
    let fix = Remediation::new(Kind::RetryForgeAttach, Some("gitea".to_owned()));
    assert_eq!(question.candidates, std::slice::from_ref(&fix));
    let order = agent.advised(&queue(), question, Some(advice(Some("retry_forge_attach"))), at(0.0));
    assert_eq!(order.unwrap().fix, fix);
    let event = newest(&agent);
    assert_eq!(event.source, Source::Advisor);
    assert_eq!(event.explanation.unwrap(), "it flapped");
}

#[test]
fn a_model_that_only_says_it_is_sure_needs_approval() {
    let mut agent = agent(policy());
    let question = ask(&mut agent, &queue(), 0.0);
    let mut advice = advice(Some("retry_forge_attach"));
    advice.is_self_reported = true;
    assert_eq!(agent.advised(&queue(), question, Some(advice), at(0.0)), None);
    assert_eq!(newest(&agent).outcome, Outcome::Pending);
}

/// Neither a command, nor a repair for another problem, nor the choice of none, nor silence does anything.
#[test]
fn what_the_rules_do_not_allow_is_ignored() {
    let answers = [
        Some(advice(Some("run_shell_command"))),
        Some(advice(Some("recycle_instance"))),
        Some(advice(None)),
        None,
    ];
    for answer in answers {
        let mut agent = agent(policy());
        let question = ask(&mut agent, &queue(), 0.0);
        assert_eq!(agent.advised(&queue(), question, answer, at(0.0)), None);
        let event = newest(&agent);
        assert_eq!((event.outcome, event.source), (Outcome::Surfaced, Source::Advisor));
        assert_eq!((event.detail.as_str(), event.remediation), ("503", None));
    }
}

#[test]
fn a_choice_cannot_make_a_repair_automatic() {
    let mut agent = agent(policy());
    let signal = Signal::new(SignalKind::SpawnFailures, "exit 1").about("docker");
    let question = ask(&mut agent, &signal, 0.0);
    let order = agent.advised(&signal, question, Some(advice(Some("repair_runtime"))), at(0.0));
    assert_eq!(order, None);
    assert_eq!(newest(&agent).outcome, Outcome::Pending);
}

#[test]
fn a_doubtful_choice_is_only_shown() {
    let mut agent = agent(policy());
    let question = ask(&mut agent, &queue(), 0.0);
    let mut advice = advice(Some("retry_forge_attach"));
    advice.is_confident = false;
    assert_eq!(agent.advised(&queue(), question, Some(advice), at(0.0)), None);
    assert_eq!(
        newest(&agent).detail,
        "503 (small suggests: re-attach account gitea, but is not sure)"
    );
    assert_eq!(pass(&mut agent, &queue(), &everything(), 100.0), Step::Wait);
}

#[test]
fn without_an_advisor_the_user_sees_the_problem() {
    let mut agent = agent(policy());
    let question = ask(&mut agent, &queue(), 0.0);
    agent.unadvised(&queue(), question, at(0.0));
    let event = newest(&agent);
    assert_eq!((event.outcome, event.source), (Outcome::Surfaced, Source::Playbook));
}

#[test]
fn a_choice_that_did_not_help_is_shown_once() {
    for (ending, word) in [(Ending::Succeeded, "ran"), (Ending::Failed, "failed")] {
        let mut agent = agent(policy());
        let question = ask(&mut agent, &queue(), 0.0);
        let order = agent.advised(&queue(), question, Some(advice(Some("retry_forge_attach"))), at(0.0));
        agent.finish(&order.unwrap().id, ending, "done", at(0.0).now);
        assert_eq!(pass(&mut agent, &queue(), &everything(), 10.0), Step::Wait);
        assert_eq!(agent.journal().newest_first().len(), 1, "it may still help");
        for seconds in [61.0, 200.0] {
            assert_eq!(pass(&mut agent, &queue(), &everything(), seconds), Step::Wait);
        }
        assert_eq!(agent.journal().newest_first().len(), 2);
        assert_eq!(
            newest(&agent).detail,
            format!("spy chose re-attach account gitea, which {word}, and the problem remains: 503")
        );
    }
}

/// Nothing is said about a choice that was put off or a problem that only the rules handled.
#[test]
fn an_escalated_problem_stays_quiet() {
    let mut agent = agent(policy());
    let question = ask(&mut agent, &queue(), 0.0);
    let order = agent.advised(&queue(), question, Some(advice(Some("retry_forge_attach"))), at(0.0));
    agent.finish(&order.unwrap().id, Ending::Deferred, "busy", at(0.0).now);
    assert_eq!(pass(&mut agent, &queue(), &everything(), 100.0), Step::Wait);
    assert_eq!(outcomes(&agent), [Outcome::Expired]);
}

#[test]
fn what_the_engine_did_itself_is_recorded_and_the_rest_expires_with_it() {
    let mut agent = agent(policy());
    let fix = Remediation::new(Kind::RecycleInstance, Some("kinhin-1-a".to_owned()));
    agent.note(&gone(), fix, "removed".to_owned(), at(0.0));
    pass(&mut agent, &disk(), &disk_rules(false), 1.0);
    agent.expire(at(2.0).now);
    assert_eq!(outcomes(&agent), [Outcome::Expired, Outcome::Succeeded]);
    assert_eq!(newest(&agent).id, "h-00000000", "the id before it is taken");
}
