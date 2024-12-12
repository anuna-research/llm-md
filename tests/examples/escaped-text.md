### context >>>
title = "Escaped Text and Comments Test"
description = "Tests escaped text blocks and comments"

### User >>> Assistant
;; This is a comment

Regular text here

```code block```
This is escaped text
with multiple lines
```

;; Another comment
More regular text

### Assistant >>> User
```json
{
  "type": "escaped",
  "format": "json"
}
```
