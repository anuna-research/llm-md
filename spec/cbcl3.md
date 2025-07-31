```
; CBCL Grammar - Common Business Communication Language
; Version 2.0 - With Dialects, Extensions, and Formal Semantics

; ==== Top-level Message Structure ====
cbcl-message    = dialect-message / core-message
dialect-message = "#lang" SP dialect-spec SP message-body
core-message    = "(" performative [SP message-attributes] ")"

; ==== Dialect System ====
dialect-spec    = dialect-name [SP dialect-version] [SP dialect-params]
dialect-name    = "cbcl" / "cbcl-finance" / "cbcl-logistics" / "cbcl-legal" / 
                  "cbcl-iot" / "cbcl-healthcare" / "cbcl-energy" / 
                  "cbcl-automotive" / "cbcl-aerospace" / custom-dialect
dialect-version = number
dialect-params = "(" param-list ")"
param-list     = param *(SP param)
param          = keyword SP value
custom-dialect = 1*( ALPHA / DIGIT / "-" / "_" )

; Dialect negotiation
dialect-query   = "what-languages"
dialect-response = "(" "languages" SP language-list ")"
language-list   = language-spec *(SP language-spec)
language-spec   = "(" dialect-name [SP capabilities] ")"
capabilities    = "(" capability *(SP capability) ")"
capability      = performative / "extension" / "semantic-level"

; ==== Extensible Performative System ====
message-body    = core-message / extended-message / semantic-message / 
                  compound-message / template-message

; Core performatives (unchanged)
performative    = core-performative / extended-performative
core-performative = gossip / message / hello / ask / share / remember / 
                   forget / propose / offer / reply / grant / deny / 
                   listen / pipe / help / time-op / cancel / update /
                   accept-proposal / reject-proposal / dialect-query

; Extension mechanism
extended-performative = "(" "extend" SP namespace SP performative-name SP params ")"
namespace       = identifier
performative-name = identifier
params          = operand *(SP operand)

; Semantic layer
semantic-message = "(" "semantics" SP semantic-spec SP message-body ")"
semantic-spec   = speech-act-spec / business-rule-spec / temporal-spec / 
                  verification-spec

speech-act-spec = "(" "speech-act" SP act-type SP preconditions SP effects ")"
act-type        = "directive" / "commissive" / "assertive" / "declarative" / "expressive"
preconditions   = "(" "pre" SP condition-list ")"
effects         = "(" "post" SP effect-list ")"
effect-list     = effect *(SP effect)
effect          = state-change / obligation / permission-change

business-rule-spec = "(" "business-rule" SP rule-id SP rule-body ")"
rule-body       = "(" "when" SP condition SP "then" SP action [SP "unless" SP exception] ")"
action          = message-body / state-change
exception       = condition

temporal-spec   = "(" "temporal" SP temporal-logic-expr ")"
temporal-logic-expr = "(" temporal-op SP time-expr SP message-body ")"
temporal-op     = "eventually" / "always" / "until" / "next"

verification-spec = "(" "verify" SP proof-system SP proof-data ")"
proof-system    = "linear-logic" / "temporal-logic" / "deontic-logic" / "business-logic"
proof-data      = s-expression

; Compound operations
compound-message = "(" compound-op SP message-list ")"
compound-op     = "sequence" / "parallel" / "choice" / "conditional"
message-list    = message-body *(SP message-body)

; Template system
template-message = "(" "template" SP template-id SP param-list SP message-body ")" /
                   "(" "use" SP template-id SP binding-list ")"
template-id     = identifier
binding-list    = "(" binding *(SP binding) ")"
binding         = "$" identifier SP value

; ==== Message Attributes ====
message-attributes = attribute *(SP attribute)
attribute       = importance-attr / uncertainty-attr / message-id-attr / 
                  conversation-attr / security-attr / priority-attr

importance-attr = ":importance" SP 1*3DIGIT
uncertainty-attr = ":uncertainty" SP number
message-id-attr = ":id" SP message-id
conversation-attr = ":conversation" SP thread-id / ":reply-to" SP message-id
security-attr   = ":encrypted" / ":signed" SP signature-data
priority-attr   = ":priority" SP priority-level
signature-data  = string
priority-level  = "low" / "normal" / "high" / "urgent" / "emergency"

; ==== Core Message Performatives ====
gossip          = "gossip" SP gossip-target SP content [SP thread-id]
gossip-target   = agent-id / network-id / group-id / broadcast-target
broadcast-target = "*" / "nearby" / "trusted"

message         = "message" SP agent-id SP content [SP thread-id]
hello           = "hello" [SP agent-capabilities]
agent-capabilities = "(" capability-list ")"
capability-list = capability *(SP capability)

ask             = "ask" SP askable [SP conditions]
askable         = tradeable / information-request / service-request
information-request = "(" "info" SP info-type [SP info-params] ")"
info-type       = "status" / "capabilities" / "resources" / "history" / custom-info
info-params     = param-list
service-request = "(" "service" SP service-name [SP service-params] ")"
service-name    = identifier
service-params  = param-list

share           = "share" SP shareable [SP access-conditions]
shareable       = tradeable / information / capability
information     = "(" "info" SP info-content ")"
info-content    = s-expression / typed-data

remember        = "remember" SP resource-id [SP content] [SP retention-policy]
forget          = "forget" SP resource-id [SP forget-conditions]
retention-policy = "(" "retain" SP duration [SP "priority" SP priority-level] ")"
forget-conditions = "(" "when" SP condition ")"

; ==== Transaction Performatives ====
propose         = "propose" SP proposal-content [SP proposal-options]
proposal-content = offer-clause SP ask-clause / complex-proposal
offer-clause    = "(" "offer" SP tradeable [SP offer-conditions] ")"
ask-clause      = "(" "ask" SP tradeable [SP ask-conditions] ")"
complex-proposal = "(" "exchange" SP exchange-terms ")"
exchange-terms  = exchange-term *(SP exchange-term)
exchange-term   = "(" agent-id SP "gives" SP tradeable SP "receives" SP tradeable ")"

proposal-options = "(" proposal-option *(SP proposal-option) ")"
proposal-option = ":valid-until" SP time-expr / 
                  ":escrow" SP agent-id /
                  ":partial-accept" SP boolean /
                  ":negotiable" SP negotiable-terms
negotiable-terms = "(" tradeable-aspect *(SP tradeable-aspect) ")"
tradeable-aspect = "price" / "quantity" / "timing" / "quality"

offer           = "offer" SP tradeable [SP offer-conditions]
offer-conditions = conditions

; ==== Response Performatives ====
reply           = "reply" SP reply-content [SP reply-context]
reply-content   = response-type / nested-performative / compound-response
response-type   = "accept" / reject-response / sorry-response / 
                  thinking-response / counter-response

reject-response = "(" "reject" [SP reason-code] [SP reason-text] ")"
sorry-response  = "(" "sorry" [SP reason-code] [SP reason-text] ")"
thinking-response = "(" "thinking" [SP estimated-duration] [SP progress-callback] ")"
counter-response = "(" "counter" SP counter-proposal ")"
counter-proposal = proposal-content

progress-callback = "(" "callback" SP callback-interval ")"
callback-interval = duration

compound-response = "(" "partial" SP partial-accepts ")"
partial-accepts = partial-accept *(SP partial-accept)
partial-accept  = "(" tradeable SP acceptance-level ")"
acceptance-level = number  ; 0.0 to 1.0

nested-performative = "(" performative ")"
reply-context   = ":context" SP context-info
context-info    = s-expression

; Explicit proposal responses
accept-proposal = "accept-proposal" SP proposal-id [SP acceptance-conditions]
reject-proposal = "reject-proposal" SP proposal-id [SP rejection-reason]
proposal-id     = message-id
acceptance-conditions = conditions
rejection-reason = reason-text SP reason-code

; ==== Modification Performatives ====
cancel          = "cancel" SP cancellable [SP cancellation-reason]
cancellable     = reference-id / "all" / "pending"
cancellation-reason = reason-text

update          = "update" SP message-id SP update-content
update-content  = message-body / "(" "modify" SP modification-list ")"
modification-list = modification *(SP modification)
modification    = "(" field-path SP new-value ")"
field-path      = identifier *("." identifier)
new-value       = value

reference-id    = message-id / resource-id / transaction-id / thread-id
transaction-id  = "@" "tx-" uuid

; ==== Access Control ====
grant           = "grant" SP grantable SP agent-id SP permissions 
                  [SP grant-conditions]
deny            = "deny" SP deniable SP agent-id SP permissions 
                  [SP deny-conditions]

grantable       = tradeable / capability / information
deniable        = grantable
permissions     = permissions-string / permissions-object
permissions-string = DQUOTE 1*permission-char DQUOTE
permission-char = "r" / "w" / "x" / "d" / "c" / "s"  ; read/write/execute/delete/create/share
permissions-object = "(" permission-spec *(SP permission-spec) ")"
permission-spec = "(" permission-type SP permission-scope [SP permission-limits] ")"
permission-type = "read" / "write" / "execute" / "delete" / "create" / "share" / "admin"
permission-scope = "all" / resource-pattern / time-limited
permission-limits = "(" limit-spec *(SP limit-spec) ")"
limit-spec      = "count" SP number / "rate" SP rate-limit / "size" SP size-limit
rate-limit      = number SP "/" SP time-unit
size-limit      = number SP size-unit
size-unit       = "bytes" / "kb" / "mb" / "gb"

grant-conditions = conditions
deny-conditions = conditions

; ==== Complex Operations ====
listen          = "listen" SP listen-target SP listen-spec
listen-target   = network-id / agent-id / event-pattern
listen-spec     = function-ref / "(" "filter" SP filter-expr [SP "action" SP action-spec] ")"
filter-expr     = boolean-expr / pattern-match
pattern-match   = "(" "matches" SP pattern ")"
pattern         = string / regex
regex           = "/" string "/"
action-spec     = message-body

pipe            = "pipe" SP pipeable SP pipeline
pipeable        = tradeable / s-expression / data-stream
pipeline        = function-ref *(SP pipe-operator SP function-ref)
pipe-operator   = "|" / "||" / "&"  ; sequential / parallel / conditional
data-stream     = "(" "stream" SP stream-id [SP stream-params] ")"
stream-id       = identifier
stream-params   = param-list

help            = "help" SP help-target [SP help-context]
help-target     = function-ref / "general" / "syntax" / dialect-name
help-context    = "(" "context" SP context-params ")"
context-params  = param-list

; ==== Workflow and Orchestration ====
workflow        = "(" "workflow" SP workflow-id SP workflow-spec ")"
workflow-spec   = step-list [SP error-handling] [SP success-conditions]
step-list       = step *(SP step)
step            = "(" "step" SP step-id SP message-body [SP step-dependencies] [SP step-conditions] ")"
step-dependencies = "(" "depends" SP step-id-list ")"
step-id-list    = step-id *(SP step-id)
step-id         = identifier
step-conditions = conditions

error-handling  = "(" "on-error" SP error-actions ")"
error-actions   = error-action *(SP error-action)
error-action    = "(" error-type SP message-body ")"
error-type      = "timeout" / "rejection" / "network-error" / "security-error"

success-conditions = "(" "success-when" SP condition-list ")"

; ==== Identifiers and References ====
agent-id        = "@" identifier [agent-metadata]
agent-metadata  = "(" agent-property *(SP agent-property) ")"
agent-property  = ":role" SP role / ":location" SP location / 
                  ":capability" SP capability / ":trust-level" SP trust-level
role            = identifier
location        = coordinate / address / "unknown"
trust-level     = number  ; 0.0 to 1.0

resource-id     = "@" identifier [resource-metadata]
resource-metadata = "(" resource-property *(SP resource-property) ")"
resource-property = ":type" SP resource-type / ":owner" SP agent-id / 
                   ":location" SP location / ":expires" SP time-expr
resource-type   = identifier

network-id      = "@" identifier "-network"
group-id        = "@" identifier "-group"
function-ref    = "@" identifier [function-signature]
function-signature = "(" input-types SP "->" SP output-types ")"
input-types     = type-list
output-types    = type-list
type-list       = type-spec *(SP type-spec)
type-spec       = primitive-type / complex-type
primitive-type  = "string" / "number" / "boolean" / "agent" / "resource"
complex-type    = "(" type-name [SP type-params] ")"
type-name       = identifier
type-params     = param-list

thread-id       = "@" uuid
message-id      = "@" "msg-" uuid
workflow-id     = "@" "wf-" uuid
identifier      = 1*( ALPHA / DIGIT / "-" / "_" )
uuid            = 8HEXDIG "-" 4HEXDIG "-" 4HEXDIG "-" 4HEXDIG "-" 12HEXDIG

; ==== Values and Data Types ====
value           = atom / s-expression / typed-data / stream-ref
operand         = value / keyword-value
keyword-value   = keyword SP value

tradeable       = resource-ref / payment / service-ref / information-ref
resource-ref    = resource-id / rich-resource
rich-resource   = "(" "resource" SP resource-id SP resource-attrs ")"
resource-attrs  = resource-attr *(SP resource-attr)
resource-attr   = quality-attr / quantity-attr / constraint-attr / meta-attr

quality-attr    = "(" "quality" SP quality-metrics ")"
quality-metrics = quality-metric *(SP quality-metric)
quality-metric  = "(" quality-dimension SP quality-value ")"
quality-dimension = identifier
quality-value   = number / identifier

quantity-attr   = "(" "quantity" SP amount [SP unit] ")"
unit            = identifier

constraint-attr = "(" "constraint" SP constraint-list ")"
constraint-list = constraint *(SP constraint)
constraint      = temporal-constraint / spatial-constraint / 
                  conditional-constraint / dependency-constraint

temporal-constraint = "(" "valid" SP time-interval ")" /
                     "(" "deadline" SP time-expr ")"
spatial-constraint = "(" "location" SP location-spec ")"
conditional-constraint = "(" "requires" SP condition ")"
dependency-constraint = "(" "depends-on" SP resource-ref ")"

meta-attr       = "(" "meta" SP key SP value ")"
key             = identifier

payment         = "$" payment-network "::" amount ["-" payment-unit] [payment-conditions]
payment-network = identifier
amount          = number
payment-unit    = "per-" identifier
payment-conditions = "(" payment-condition *(SP payment-condition) ")"
payment-condition = escrow-condition / installment-condition / currency-condition
escrow-condition = "(" "escrow" SP agent-id [SP escrow-terms] ")"
escrow-terms    = "(" escrow-term *(SP escrow-term) ")"
escrow-term     = "release-on" SP condition / "timeout" SP duration
installment-condition = "(" "installments" SP installment-schedule ")"
installment-schedule = installment *(SP installment)
installment     = "(" amount SP time-expr ")"
currency-condition = "(" "exchange-rate" SP rate [SP "tolerance" SP tolerance] ")"
rate            = number
tolerance       = number

service-ref     = "(" "service" SP service-id [SP service-params] ")"
service-id      = identifier

information-ref = "(" "information" SP info-id [SP info-constraints] ")"
info-id         = identifier
info-constraints = constraint-list

stream-ref      = "(" "stream" SP stream-id ")"

; ==== Content Types ====
content         = s-expression / resource-ref / typed-data / content-reference
content-reference = "#" identifier  ; Reference to stored content

typed-data      = "(" "data" SP mime-type SP data-content [SP data-metadata] ")"
mime-type       = string
data-content    = string / base64-data / uri-reference
base64-data     = "(" "base64" SP string ")"
uri-reference   = "(" "uri" SP uri ")"
uri             = string
data-metadata   = "(" data-meta-attr *(SP data-meta-attr) ")"
data-meta-attr  = "size" SP number / "checksum" SP string / "encoding" SP string

s-expression    = "(" element *(SP element) ")"
element         = atom / s-expression / list-comprehension
list-comprehension = "[" SP expression SP "for" SP variable SP "in" SP iterable 
                    [SP "if" SP condition] SP "]"
expression      = atom / s-expression
variable        = identifier
iterable        = s-expression / range-expr
range-expr      = "(" "range" SP start SP end [SP step] ")"
start           = number
end             = number
step            = number

atom            = identifier / number / string / keyword / boolean / 
                  coordinate / address / null-value
boolean         = "true" / "false"
null-value      = "null" / "nil"
keyword         = ":" identifier
number          = ["-"] integer ["." decimal-part] [exponent-part]
integer         = 1*DIGIT
decimal-part    = 1*DIGIT
exponent-part   = ("e" / "E") [("+" / "-")] 1*DIGIT
string          = DQUOTE *string-char DQUOTE
string-char     = %x20-21 / %x23-5B / %x5D-7E / escape-sequence
escape-sequence = "\" escape-char
escape-char     = DQUOTE / "\" / "/" / "b" / "f" / "n" / "r" / "t" / unicode-escape
unicode-escape  = "u" 4HEXDIG

; ==== Time System ====
time-op         = now / interval / before / after / schedule
now             = "now"
interval        = "(" "interval" SP time-expr SP time-expr ")"
time-interval   = interval
before          = "(" "before?" SP time-expr ")"
after           = "(" "after?" SP time-expr ")"
schedule        = "(" "schedule" SP schedule-spec ")"
schedule-spec   = cron-expr / relative-schedule / recurring-schedule

cron-expr       = "(" "cron" SP cron-pattern ")"
cron-pattern    = string  ; Standard cron format
relative-schedule = "(" "in" SP duration [SP "repeat" SP repeat-spec] ")"
recurring-schedule = "(" "every" SP duration [SP "until" SP time-expr] ")"
repeat-spec     = number / "forever"

time-expr       = time-literal / function-ref / "now" / arithmetic-time / 
                  iso-datetime / relative-time
time-literal    = "(" "time" SP timezone SP year SP month SP day SP hour SP minute [SP second] ")"
arithmetic-time = "(" arithmetic-op SP time-expr SP duration ")"
arithmetic-op   = "+" / "-"
iso-datetime    = string  ; ISO 8601 format
relative-time   = "(" relative-op SP duration [SP "from" SP time-expr] ")"
relative-op     = "in" / "ago"

timezone        = identifier / utc-offset
utc-offset      = ("+" / "-") 2DIGIT ":" 2DIGIT
year            = 4DIGIT
month           = 2DIGIT
day             = 2DIGIT
hour            = 2DIGIT
minute          = 2DIGIT
second          = 2DIGIT

duration        = number SP time-unit
time-unit       = "nanoseconds" / "microseconds" / "milliseconds" / "seconds" / 
                  "minutes" / "hours" / "days" / "weeks" / "months" / "years"

; ==== Conditions and Logic ====
conditions      = "(" condition-list ")"
condition-list  = condition *(SP condition)
condition       = simple-condition / compound-condition / quantified-condition

simple-condition = pre-condition / post-condition / completion-condition / 
                  state-condition / temporal-condition / security-condition
pre-condition   = "(" "pre" SP boolean-expr ")"
post-condition  = "(" "post" SP boolean-expr ")"
completion-condition = "(" "complete" SP boolean-expr ")"
state-condition = "(" "state" SP state-check ")"
temporal-condition = "(" "temporal" SP temporal-expr ")"
security-condition = "(" "security" SP security-check ")"

compound-condition = "(" logical-op SP condition-list ")"
logical-op      = "and" / "or" / "not" / "implies" / "iff"

quantified-condition = "(" quantifier SP variable-list SP condition ")"
quantifier      = "forall" / "exists" / "count"
variable-list   = variable *(SP variable)

; Boolean expressions and fact checking
boolean-expr    = simple-bool / compound-bool / fact-check / comparison / 
                  pattern-check / existence-check
simple-bool     = "true" / "false" / before / after
compound-bool   = "(" bool-op SP boolean-expr *(SP boolean-expr) ")"
bool-op         = "and" / "or" / "not" / "xor"

fact-check      = "(" fact-operator SP fact-predicate ")"
fact-operator   = "is?" / "was?" / "will-be?" / "can?" / "should?" / "must?"
fact-predicate  = shared-fact / remembered-fact / access-fact / 
                  payment-fact / state-fact / execution-fact / agent-fact

shared-fact     = "(" "shared" SP shareable ")"
remembered-fact = "(" "remembered" SP resource-id [SP content-pattern] ")"
access-fact     = "(" "has-access" SP agent-id SP tradeable SP permissions ")"
payment-fact    = "(" "payment-received" SP payment [SP "from" SP agent-id] ")"
state-fact      = "(" "state" SP state-subject SP state-name [SP state-value] ")"
execution-fact  = "(" "executed" SP function-ref [SP "with" SP pipeable] ")"
agent-fact      = "(" "agent" SP agent-id SP agent-property ")"

state-subject   = resource-id / agent-id / "system"
state-name      = identifier
state-value     = atom / pattern
state-check     = state-fact
content-pattern = string / regex

comparison      = "(" comparison-op SP comparable SP comparable ")"
comparison-op   = "=" / "!=" / "<" / ">" / "<=" / ">=" / "~=" ; ~= for approximate
comparable      = number / string / time-expr / quantity-expr

pattern-check   = "(" "matches" SP value SP pattern ")"
existence-check = "(" "exists" SP resource-ref ")"

quantity-expr   = "(" quantity-op SP quantity *(SP quantity) ")"
quantity-op     = "sum" / "avg" / "min" / "max" / "count"
quantity        = number [SP unit]

temporal-expr   = temporal-op SP time-expr [SP time-expr]

security-check  = authentication-check / authorization-check / integrity-check
authentication-check = "(" "authenticated" SP agent-id [SP "method" SP auth-method] ")"
authorization-check = "(" "authorized" SP agent-id SP action-spec ")"
integrity-check = "(" "verified" SP data-reference [SP "method" SP verification-method] ")"
auth-method     = identifier
verification-method = identifier
data-reference  = resource-ref / message-id

; ==== Agreement Operations ====
agreement       = "(" "agree?" SP agreement-spec ")"
agreement-spec  = threshold SP frequency SP agent-list [SP consensus-method]
threshold       = number
frequency       = "always" / "once" / count-spec / time-spec
count-spec      = "(" "count" SP number ")"
time-spec       = "(" "until" SP time-expr ")" / "(" "within" SP duration ")"
agent-list      = "(" agent-id *(SP agent-id) ")"
consensus-method = "majority" / "unanimous" / "weighted" / custom-consensus
custom-consensus = identifier

; ==== Interoperability and Bridges ====
bridge-message  = "(" "bridge" SP target-system SP translation-spec SP message-body ")"
target-system   = "fipa-acl" / "kqml" / "http-api" / "grpc" / "graphql" / 
                  "blockchain" / "email" / "slack" / custom-system
custom-system   = identifier

translation-spec = "(" "mapping" SP mapping-rules ")"
mapping-rules   = mapping-rule *(SP mapping-rule)
mapping-rule    = "(" source-element SP "->" SP target-element ")"
source-element  = performative / field-name / value-pattern
target-element  = string / template-expr
field-name      = identifier
value-pattern   = pattern
template-expr   = string  ; With ${variable} substitutions

; ==== Location and Geography ====
location        = coordinate / address / region / "virtual"
coordinate      = "(" "coord" SP latitude SP longitude [SP altitude] ")"
latitude        = number
longitude       = number
altitude        = number
address         = "(" "address" SP address-components ")"
address-components = address-component *(SP address-component)
address-component = street / city / state / country / postal-code
street          = "(" "street" SP string ")"
city            = "(" "city" SP string ")"
state           = "(" "state" SP string ")"
country         = "(" "country" SP string ")"
postal-code     = "(" "postal" SP string ")"
region          = "(" "region" SP region-spec ")"
region-spec     = "(" "radius" SP coordinate SP distance ")" /
                  "(" "polygon" SP coordinate-list ")"
coordinate-list = coordinate *(SP coordinate)
distance        = number SP distance-unit
distance-unit   = "meters" / "km" / "miles" / "feet"

location-spec   = location / location-pattern
location-pattern = "(" "near" SP location [SP distance] ")" /
                  "(" "within" SP region ")"

; ==== Security and Privacy ====
security-attr   = encryption-attr / signature-attr / privacy-attr
encryption-attr = "(" "encrypted" [SP encryption-method] [SP key-reference] ")"
signature-attr  = "(" "signed" SP signature-reference [SP cert-chain] ")"
privacy-attr    = "(" "privacy" SP privacy-level [SP privacy-methods] ")"

encryption-method = identifier
key-reference   = identifier
signature-reference = string
cert-chain      = certificate *(SP certificate)
certificate     = string
privacy-level   = "public" / "private" / "confidential" / "secret"
privacy-methods = privacy-method *(SP privacy-method)
privacy-method  = "anonymize" / "pseudonymize" / "encrypt" / "differential-privacy"

; ==== Error Handling ====
error-message   = "(" "error" SP error-code SP error-description [SP error-context] ")"
error-code      = identifier
error-description = string
error-context   = s-expression

reason-code     = error-code / success-code
success-code    = identifier
reason-text     = string

; ==== Basic Elements ====
SP              = 1*( %x20 / %x09 / %x0A / %x0D )  ; Whitespace
ALPHA           = %x41-5A / %x61-7A                ; A-Z / a-z
DIGIT           = %x30-39                          ; 0-9
HEXDIG          = DIGIT / %x41-46 / %x61-66        ; 0-9, A-F, a-f
DQUOTE          = %x22                             ; "
LPAREN          = %x28                             ; (
RPAREN          = %x29                             ; )
```

## Example Usage with Dialects:

### 1. Financial Trading Dialect

```lisp
#lang cbcl-finance v2.1 (market "NYSE" timezone "EST")

(propose 
  (offer @AAPL-shares-1000 
    (quality (price-per-share 150.25) (market-hours true)))
  (ask $USD::150250 
    (escrow @clearing-house (release-on (settlement T+2)))))
```

### 2. IoT Device Dialect
```lisp
#lang cbcl-iot v1.0 (protocol "MQTT" qos 1)

(gossip @sensor-network 
  (share @temperature-reading-kitchen 
    (data "application/json" "{\"temp\": 23.5, \"humidity\": 45}")
    (meta freshness 5-seconds location (coord 40.7128 -74.0060))))
```

### 3. Legal Contract Dialect
```lisp
#lang cbcl-legal v1.0 (jurisdiction "NY" contract-type "service-agreement")

(semantics 
  (business-rule contract-formation
    (when (and (is? (signed @contract-draft @party1))
               (is? (signed @contract-draft @party2)))
     then (declare @contract-binding)
     unless (is? (before? @cooling-off-deadline))))
  
  (propose 
    (offer @legal-services-retainer)
    (ask $USD::5000-per-month 
      (installments ($USD::5000 "2024-01-01") ($USD::5000 "2024-02-01")))))
```

### 4. Healthcare Data Sharing Dialect
```lisp
#lang cbcl-healthcare v1.0 (compliance "HIPAA" anonymization-level 5)

(grant @patient-data-cohort-2024 @research-institute "r"
  ((pre-condition 
    (and (is? (authenticated @research-institute method "PKI"))
         (is? (authorized @research-institute (action research-study-IRB-2024-045)))
         (agree? 0.75 within 24-hours (@ethics-board @data-owner @patient-advocate))))
   (privacy differential-privacy anonymize)
   (post-condition 
    (pipe @access-log @audit-trail @compliance-dashboard))))
```

### 5. Dialect Capability Discovery
```lisp
; Query what languages an agent supports
(message @trading-bot what-languages)

; Response
(reply 
  (languages 
    (cbcl-finance (propose offer ask counter-proposal market-data))
    (cbcl-core (message gossip hello))
    (cbcl-legal (contract-negotiation escrow dispute-resolution))))

; Adaptive communication based on capabilities
#lang cbcl-finance v2.0

(semantics 
  (speech-act directive
    (pre (can? (execute @trading-bot @market-order)))
    (post (will-be? (executed @market-order))))
  
  (extend trading algorithmic-order 
    @TSLA-momentum-strategy 
    (trigger (when (> @TSLA-price 200)))
    (quantity 500)
    (limit-price 205.50)))
```
