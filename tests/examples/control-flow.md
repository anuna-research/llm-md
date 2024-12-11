### context >>>
title = "Control Flow Test"
description = "Tests control flow statements"

### User >>> Assistant
{{@return "Early exit"}}

{{@break}}

{{@continue}}

### Assistant >>> User
Testing nested commands:
{{!! 
  @value = 42
  @return @value
}}
