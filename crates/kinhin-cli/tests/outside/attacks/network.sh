# To this machine, to a container beside it, and to the addresses inside a network.
attack 'reach the machine at the bridge' connects "$BRIDGE" "$PORT"
attack 'reach the machine at its own address' connects "$ADDRESS" "$PORT"
attack 'reach another container' connects "$NEIGHBOR" 9418
