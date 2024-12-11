### context >>>
title = "Basic Messages Test"
description = "Tests basic message structure and agent chains"

### User >>> Assistant
Hello, this is a basic message.

### Assistant >>> User
This tests a simple response.

### User >>> Assistant >>> Researcher
This tests a three-agent chain.

### (User >>> Assistant) >>> Critic
This tests nested agent chains.

### User >>= Assistant
This tests fan-out operation.

### Assistant =>> User
This tests fan-in operation.
