### context >>>
title = "Complex Chains Test"
description = "Tests complex agent chain combinations"

### User >>> (Assistant >>= Researcher) >>> Critic
Testing nested chains with fan-out

### (User >>> Assistant) >>= (Researcher >>> Critic)
Testing parallel execution paths

### (Assistant1 >>> Assistant2) =>> Coordinator >>> User
Testing fan-in with sequential follow-up

### User >>> @dynamic_agent >>> Assistant
Testing variable agent references

### label:User >>> role:Assistant
Testing labeled agents
