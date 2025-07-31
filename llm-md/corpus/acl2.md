```abnf
; Agent Communication Language (ACL) - Lisp Style
; Complete grammar with speech acts, negotiation, and resources

; ==== Core Message Structure ====
acl-message     = s-expr

s-expr          = "(" operator *( SP operand ) ")"
operator        = performative / keyword / symbol
operand         = s-expr / atom / string / number / keyword-value

; ==== Performatives (Speech Acts) ====
performative    = assertive / directive / commissive / 
                  expressive / declarative / negotiation / market

; Assertives - committing to truth
assertive       = ":inform" / ":confirm" / ":disconfirm" / 
                  ":assert" / ":agree" / ":disagree"

; Directives - getting others to act  
directive       = ":request" / ":query" / ":command" / 
                  ":subscribe" / ":cancel" / ":request-when" /
                  ":request-whenever"

; Commissives - committing to future action
commissive      = ":promise" / ":offer" / ":refuse" / 
                  ":commit" / ":guarantee"

; Expressives - expressing mental states
expressive      = ":thank" / ":apologize" / ":congratulate" /
                  ":welcome" / ":regret"

; Declaratives - changing world by declaration
declarative     = ":declare" / ":delegate" / ":revoke" /
                  ":nominate" / ":resign" / ":certify"

; Negotiation performatives
negotiation     = ":propose" / ":counter-propose" / ":cfp" /
                  ":accept-offer" / ":reject-offer" / 
                  ":withdraw" / ":bid" / ":ask"

; Market performatives
market          = ":advertise" / ":auction" / ":buy" / ":sell" /
                  ":transfer" / ":quote" / ":trade"

; ==== Message Components ====
keyword-value   = keyword SP value
keyword         = ":" 1*( ALPHA / "-" )
value           = s-expr / atom-list / atom / string / number

atom-list       = "(" *( atom / string / number ) ")"
atom            = 1*( ALPHA / DIGIT / "-" / "_" / "." / "/" )
symbol          = 1*( ALPHA / DIGIT / "-" / "_" )

; ==== Standard Message Pattern ====
; (performative
;   :sender agent
;   :receiver (agents...)  
;   :content content-expr
;   ...optional-parameters)

; ==== Agent Identifiers ====
agent-expr      = agent-name / agent-full
agent-full      = "(" agent-name *( SP agent-property ) ")"
agent-name      = symbol [ "@" address ]
address         = host [ ":" port ]
host            = 1*( ALPHA / DIGIT / "." / "-" )
port            = 1*5DIGIT

agent-property  = ":role" SP role /
                  ":capability" SP capability /
                  ":location" SP location
role            = atom
capability      = atom
location        = string / coordinate

; ==== Content Expressions ====
content-expr    = proposition / action-expr / query-expr /
                  offer-expr / resource-expr / agreement-expr

; Propositions (facts, beliefs)
proposition     = predicate-expr / logic-expr
predicate-expr  = "(" predicate *( SP argument ) ")"
predicate       = symbol
argument        = term / variable / content-expr

; Logical expressions
logic-expr      = "(" logic-op *( SP proposition ) ")"
logic-op        = "and" / "or" / "not" / "implies" / "iff"

; Quantified expressions  
quantified-expr = "(" quantifier SP variable-list SP proposition ")"
quantifier      = "forall" / "exists"
variable-list   = variable / "(" 1*variable ")"
variable        = "?" symbol
term            = atom / string / number / list-expr

; Action expressions
action-expr     = "(" "action" SP agent-expr SP action-spec ")"
action-spec     = "(" action-name *( SP parameter ) ")"
action-name     = symbol
parameter       = keyword-value / term

; Query expressions
query-expr      = "(" query-type SP query-content ")"
query-type      = "query-ref" / "query-if" / "query-all"
query-content   = variable / proposition

; ==== Resources and Trading ====
resource-expr   = "(" "resource" *( SP resource-attr ) ")"
resource-attr   = ":id" SP identifier /
                  ":type" SP resource-type /
                  ":quantity" SP quantity-expr /
                  ":quality" SP quality-expr /
                  ":owner" SP agent-expr /
                  ":location" SP location /
                  ":available" SP time-interval /
                  ":constraints" SP constraint-list

identifier      = string / symbol
resource-type   = atom  ; energy, compute, bandwidth, currency, etc.

quantity-expr   = number / "(" number SP unit ")"
unit            = atom  ; kwh, mbps, cpu-hours, usd, btc, etc.

quality-expr    = "(" *( quality-pair ) ")"
quality-pair    = "(" quality-dim SP quality-val ")"
quality-dim     = atom  ; reliability, latency, throughput, etc.
quality-val     = number / atom

constraint-list = "(" *( constraint-expr ) ")"
constraint-expr = temporal-constraint / spatial-constraint / 
                  dependency / condition

temporal-constraint = "(" "from" SP time-expr ")" /
                     "(" "until" SP time-expr ")" /
                     "(" "duration" SP duration ")"

spatial-constraint = "(" "at" SP location ")" /
                    "(" "within" SP area ")"

dependency      = "(" "requires" SP resource-ref ")" /
                  "(" "excludes" SP resource-ref ")"

condition       = "(" "if" SP proposition ")"

; ==== Negotiation Structures ====
offer-expr      = "(" "offer" *( SP offer-attr ) ")"
offer-attr      = ":give" SP resource-bundle /
                  ":receive" SP resource-bundle /
                  ":price" SP price-expr /
                  ":conditions" SP condition-list /
                  ":valid-until" SP time-expr

resource-bundle = resource-expr / "(" 1*resource-expr ")"

price-expr      = money-expr / utility-expr / exchange-expr
money-expr      = "(" "money" SP amount SP currency ")"
utility-expr    = "(" "utility" SP number ")"
exchange-expr   = "(" "exchange" SP resource-bundle ")"

amount          = number
currency        = atom  ; usd, eur, btc, eth, etc.

; ==== Agreements and Contracts ====
agreement-expr  = "(" "agreement" *( SP agreement-attr ) ")"
agreement-attr  = ":parties" SP party-list /
                  ":terms" SP term-list /
                  ":valid-from" SP time-expr /
                  ":valid-until" SP time-expr /
                  ":signatures" SP signature-list

party-list      = "(" 2*agent-expr ")"
term-list       = "(" 1*term-expr ")"
term-expr       = transfer-term / obligation-term / condition-term

transfer-term   = "(" "transfer" SP resource-expr 
                  SP ":from" SP agent-expr 
                  SP ":to" SP agent-expr ")"

obligation-term = "(" "obliged" SP agent-expr SP action-expr 
                  [ SP ":deadline" SP time-expr ] ")"

condition-term  = "(" "condition" SP proposition ")"

; ==== Protocol Support ====
protocol-expr   = "(" "protocol" SP protocol-name *( SP protocol-param ) ")"
protocol-name   = "contract-net" / "auction" / "negotiation" / atom
protocol-param  = ":phase" SP phase / 
                  ":round" SP number /
                  ":timeout" SP duration

phase           = atom  ; cfp, bidding, awarding, etc.

; ==== Conversation Management ====
conversation-params = ":conversation-id" SP conv-id /
                     ":in-reply-to" SP conv-id /
                     ":reply-with" SP conv-id /
                     ":reply-by" SP time-expr

conv-id         = string / symbol

; ==== Time and Duration ====
time-expr       = iso-datetime / relative-time / "(" "now" ")"
iso-datetime    = DQUOTE date "T" time [ timezone ] DQUOTE
date            = 4DIGIT "-" 2DIGIT "-" 2DIGIT
time            = 2DIGIT ":" 2DIGIT ":" 2DIGIT [ "." 1*DIGIT ]
timezone        = "Z" / ( ( "+" / "-" ) 2DIGIT ":" 2DIGIT )

relative-time   = "(" time-op SP duration [ SP time-expr ] ")"
time-op         = "+" / "-" / "after" / "before"
duration        = "(" number SP time-unit ")"
time-unit       = "seconds" / "minutes" / "hours" / "days" / "weeks"

time-interval   = "(" time-expr SP time-expr ")"

; ==== Location ====
coordinate      = "(" "coord" SP number SP number ")"  ; lat, long
area            = "(" "area" SP coordinate SP radius ")"
radius          = "(" number SP distance-unit ")"
distance-unit   = "meters" / "km" / "miles"

; ==== Basic Elements ====
string          = DQUOTE *string-char DQUOTE
string-char     = %x20-21 / %x23-7E / escape-seq
escape-seq      = "\" ( DQUOTE / "\" / "n" / "r" / "t" )

number          = [ "-" ] digits [ "." digits ] [ "e" [ "-" ] digits ]
digits          = 1*DIGIT

list-expr       = "(" *( term ) ")"

; ==== Character Classes ====
SP              = 1*( %x20 / %x09 / %x0A / %x0D )
ALPHA           = %x41-5A / %x61-7A  ; A-Z / a-z
DIGIT           = %x30-39            ; 0-9
DQUOTE          = %x22               ; "

; ==== Example Messages ====
; (:inform
;   :sender agent1
;   :receiver (agent2 agent3)
;   :content (temperature room1 25.5)
;   :conversation-id "conv-123")
;
; (:request
;   :sender buyer@market.com
;   :receiver seller@supplier.com
;   :content (action seller@supplier.com (deliver (resource :type energy :quantity (100 kwh))))
;   :reply-by "2024-01-01T12:00:00Z")
;
; (:propose
;   :sender seller1
;   :receiver buyer1
;   :content (offer
;     :give (resource :type electricity :quantity (1000 kwh) :quality ((reliability 0.99)))
;     :receive (money 150 usd)
;     :valid-until "2024-01-01T00:00:00Z")
;   :conversation-id "negotiation-456"
;   :protocol contract-net)
;
; (:bid
;   :sender bidder1
;   :receiver auctioneer
;   :content (offer :give (money 5000 usd) :receive (resource :id "item-789"))
;   :protocol (auction :phase bidding :round 3))
```



### Assistant >>>

```thinking

The user wants me to provide a complete, updated ABNF grammar for CBCL that incorporates all the extensions and examples we've discussed. I need to:

1. Start with the base CBCL grammar from the original
2. Add the new performatives from the planning and teamwork dialects
3. Include the dialect system syntax
4. Add the planning-specific constructs
5. Include the distributed/multi-agent constructs
6. Make sure it's comprehensive and consistent with all the examples

Let me structure this carefully, making sure to capture:
- Core message structure with dialects
- Extended performatives for planning
- Team coordination constructs
- Goal and plan representations
- Pattern matching
- Conditions and constraints
- The meta-language features (extend, dialect definitions)
```

Based on all the examples and extensions discussed, here's a comprehensive ABNF grammar for CBCL:

```abnf
; ============================================================================
; CBCL Grammar - Common Business Communication Language
; Version 4.0 - Full specification with planning and multi-agent extensions
; ============================================================================

; ==== Top-Level Message Structure ====
message             = dialect-message / core-message
dialect-message     = "(" "lang" SP dialect-spec SP message-body ")"
dialect-spec        = dialect-name [SP version] [SP dialect-options]
dialect-options     = ":extends" SP dialect-list / ":imports" SP import-spec
core-message        = "(" performative SP args *[SP ":" keyword SP value] ")"

message-body        = 1*message / extended-form
extended-form       = "(" extended-performative SP args ")"

; ==== Dialect System ====
dialect-name        = "cbcl" / "cbcl-planning" / "cbcl-teamwork" / 
                      "cbcl-trade" / "cbcl-iot" / "cbcl-legal" / 
                      "cbcl-medical" / "cbcl-wedding" / "cbcl-meta" /
                      "cbcl-shared-goals" / "cbcl-manufacturing" / symbol

version             = number "." number
dialect-list        = "(" 1*dialect-name ")"
import-spec         = "(" dialect-name [SP ":only" SP "(" 1*symbol ")"] ")"

; ==== Core Performatives ====
performative        = core-performative / extended-performative
core-performative   = "tell" / "ask" / "reply" / "offer" / "accept" / 
                      "reject" / "grant" / "deny" / "cancel" / "extend"

; ==== Extended Performatives (Planning & Coordination) ====
extended-performative = planning-performative / teamwork-performative / 
                       dialect-performative / custom-performative

planning-performative = "declare-goal" / "request-plan" / "propose-plan" /
                       "commit-to-step" / "report-progress" / 
                       "share-planning-knowledge" / "monitor-plan-execution" /
                       "distributed-goal-regression" / "declare-capability"

teamwork-performative = "form-team" / "share-mental-model" / "trigger-replan" /
                       "assume-role" / "propose-consensus" / "aggregate-progress" /
                       "declare-goal-hierarchy" / "declare-goal-dependency"

dialect-performative = "define-dialect" / "share-dialect" / "request-dialect" /
                      "install-dialect" / "dialect-definition" / 
                      "verify-dialect" / "teach-dialect"

custom-performative = symbol ; User-defined via extend

; ==== Core Message Arguments ====
args                = recipient [SP content] / 
                      query / terms / resource / plan / goal /
                      performative-args

recipient           = agent-id / group-spec / broadcast-spec / query-spec
agent-id            = "@" symbol
group-spec          = "(" "group" 1*SP agent-id ")"
broadcast-spec      = "(" "all" ")" / "(" "team-members" [SP team-id] ")"
query-spec          = "(" "any" SP "(" "?" SP predicate ")" ")"

; ==== Content Types ====
content             = s-expr / structured-content
structured-content  = goal / plan / capability / dialect-def / 
                      progress-report / consensus-proposal

; ==== Goal Representation ====
goal                = atomic-goal / conjunctive-goal / goal-spec
atomic-goal         = symbol / "(" goal-predicate SP args ")"
conjunctive-goal    = "(" "and" 1*SP goal ")"
goal-spec           = "(" goal-content 
                      [SP ":decomposition" SP goal-decomposition]
                      [SP ":capabilities" SP capability-list]
                      [SP ":required-resources" SP resource-list]
                      [SP ":deadline" SP time-spec] ")"

goal-content        = atomic-goal / conjunctive-goal
goal-decomposition  = "(" 1*goal ")"
capability-list     = "(" 1*capability ")"
resource-list       = "(" 1*resource-spec ")"

; ==== Plan Representation ====
plan                = "(" "plan"
                      SP "(" "steps" SP plan-steps ")"
                      SP "(" "links" SP causal-links ")"
                      SP "(" "constraints" SP ordering-constraints ")"
                      [SP "(" "resource-usage" SP resource-usage ")"]
                      [SP ":goal" SP goal] ")"

plan-steps          = "(" 1*plan-step ")"
plan-step           = "(" step-id SP action SP agent-id SP 
                      preconditions SP effects ")"
step-id             = symbol
action              = symbol
preconditions       = s-expr
effects             = s-expr

causal-links        = "(" 1*causal-link ")"
causal-link         = "(" from-step SP condition SP to-step ")"
from-step           = step-id / "*start*"
to-step             = step-id / "*finish*"
condition           = s-expr

ordering-constraints = "(" 1*ordering ")"
ordering            = "(" before-step SP after-step ")"
before-step         = step-id
after-step          = step-id

resource-usage      = "(" 1*resource-use ")"
resource-use        = "(" resource SP amount SP time-window ")"
time-window         = "(" time-spec SP time-spec ")"

; ==== Capabilities ====
capability          = symbol / capability-spec
capability-spec     = "(" "capability" SP action
                      [SP ":preconditions" SP preconditions]
                      [SP ":effects" SP effects]
                      [SP ":constraints" SP constraints]
                      [SP ":cost" SP cost-spec] ")"

constraints         = "(" 1*constraint ")"
constraint          = s-expr
cost-spec           = number / money / duration

; ==== Dialect Definitions ====
dialect-def         = "(" "dialect-definition" SP dialect-name SP version
                      1*SP extension-def ")"

extension-def       = "(" "extend" SP performative-name SP 
                      parameter-list SP body
                      [SP ":syntax" SP syntax-spec]
                      [SP ":semantics" SP semantics-spec]
                      [SP ":example" SP example] ")"

performative-name   = symbol
parameter-list      = "(" *parameter ")"
parameter           = symbol / "&key" / "&optional" / "&rest"
body                = s-expr
syntax-spec         = s-expr
semantics-spec      = s-expr
example             = s-expr

; ==== Planning Conditionals ====
planning-conditional = "(" "make-planning-conditional" SP 
                       action SP precondition SP effect ")"
precondition        = s-expr
effect              = s-expr

; ==== State and Mental Models ====
mental-model        = "(" "mental-model"
                      SP ":type" SP model-type
                      SP ":content" SP model-content
                      [SP ":version" SP version]
                      [SP ":update-policy" SP update-frequency] ")"

model-type          = "goal-tree" / "world-state" / "plan-state" / 
                      "team-state" / symbol
model-content       = s-expr
update-frequency    = duration / "on-change" / "periodic"

; ==== Progress and Status ====
progress-report     = "(" "progress" SP task-id SP percentage
                      [SP ":issues" SP issue-list]
                      [SP ":completed-effects" SP effect-list]
                      [SP ":next-step-ready" SP readiness] ")"

task-id             = symbol
percentage          = number "%" / number
issue-list          = "(" 1*issue ")"
issue               = s-expr
effect-list         = "(" 1*effect ")"
readiness           = boolean / step-list
step-list           = "(" 1*step-id ")"

; ==== Consensus and Voting ====
consensus-proposal  = "(" "consensus-proposal" SP proposal
                      [SP ":protocol" SP voting-protocol]
                      [SP ":deadline" SP time-spec]
                      [SP ":quorum" SP quorum-spec] ")"

proposal            = s-expr
voting-protocol     = "majority" / "unanimous" / "weighted" / 
                      "byzantine" / symbol
quorum-spec         = number / percentage

; ==== Terms and Negotiation ====
terms               = give-terms / want-terms / exchange-terms
give-terms          = "(" "give" SP content-list ")"
want-terms          = "(" "want" SP content-list ")"
exchange-terms      = "(" "exchange" SP give-list SP want-list ")"

content-list        = 1*content-item
content-item        = resource / money / data / service / s-expr
give-list           = content-list
want-list           = content-list

; ==== Resources ====
resource            = resource-spec / simple-resource
resource-spec       = "(" "resource" SP resource-name 
                      [SP ":amount" SP amount] 
                      [SP ":unit" SP unit]
                      [SP ":date" SP date]
                      [SP ":capacity" SP number] ")"
simple-resource     = string / symbol
resource-name       = string / symbol
amount              = number
unit                = symbol

; ==== Services ====
service             = "(" "service" SP service-type
                      [SP ":duration" SP duration]
                      [SP ":staff" SP number]
                      [SP ":includes" SP feature-list] ")"
service-type        = symbol / string
feature-list        = "(" 1*feature ")"
feature             = symbol

; ==== Money ====
money               = "(" "$" SP amount [SP currency] ")"
currency            = "USD" / "EUR" / "GBP" / "BTC" / "ETH" / symbol

; ==== Data ====
data                = "(" "data" SP mime-type SP payload ")"
mime-type           = string
payload             = string / base64-data / json-data / xml-data / s-expr
base64-data         = "(" "base64" SP string ")"
json-data           = "(" "json" SP string ")"
xml-data            = "(" "xml" SP string ")"

; ==== Patterns ====
pattern             = literal / variable / predicate-pattern / 
                      kleene-pattern / type-pattern
literal             = atom / s-expr
variable            = "?" symbol
predicate-pattern   = "(" "?" SP predicate ")"
kleene-pattern      = "(" "*" SP pattern ")"
type-pattern        = "(" ":type" SP type-name SP pattern ")"
type-name           = symbol

; ==== Predicates and Conditions ====
predicate           = boolean-expr / state-check / capability-check / 
                      custom-predicate
boolean-expr        = and-expr / or-expr / not-expr / comparison
and-expr            = "(" "and" 1*SP condition ")"
or-expr             = "(" "or" 1*SP condition ")"
not-expr            = "(" "not" SP condition ")"
comparison          = "(" comparison-op SP value SP value ")"
comparison-op       = "=" / "<" / ">" / "<=" / ">=" / "!="

state-check         = has-check / can-check / knows-check / available-check
has-check           = "(" "has" SP agent SP resource ")"
can-check           = "(" "can" SP agent SP action ")"
knows-check         = "(" "knows" SP agent SP fact ")"
available-check     = "(" "available" SP resource SP time-spec ")"

capability-check    = "(" "has-capability" SP agent SP capability ")" /
                      "(" "has-capabilities" SP agent SP capability-list ")" /
                      "(" "can-plan-for" SP goal ")" /
                      "(" "provides" SP service ")"

custom-predicate    = "(" predicate-name 1*SP arg ")"
predicate-name      = symbol

; ==== Permissions ====
permissions         = permission-list / permission-string
permission-list     = "(" 1*permission ")"
permission          = "read" / "write" / "execute" / "delete" / "admin" / symbol
permission-string   = string ; e.g., "rwx"

; ==== Time Specifications ====
time-spec           = absolute-time / relative-time / time-expr
absolute-time       = "(" "at" SP timestamp ")"
relative-time       = "(" "in" SP duration ")" / 
                      "(" "after" SP duration ")" /
                      "(" "before" SP timestamp ")"
time-expr           = "(" "now" ")" / "(" "+" SP time-spec SP duration ")"
timestamp           = string ; ISO 8601
duration            = "(" "duration" SP number SP time-unit ")"
time-unit           = "ms" / "sec" / "min" / "hour" / "day" / "week" / 
                      "month" / "year"

; ==== Metadata ====
keyword             = ":" symbol
value               = s-expr
common-keywords     = ":id" / ":thread" / ":priority" / ":timeout" / 
                      ":ttl" / ":requires-ack" / ":on-success" / 
                      ":on-failure" / ":persistent" / ":real-time" /
                      ":confidence" / ":alternatives" / ":valid" /
                      ":signed-by" / ":encrypted" / ":trace"

priority            = "low" / "normal" / "high" / "critical" / number
thread-id           = symbol
msg-ref             = symbol

; ==== State Machine Constructs ====
state-machine       = "(" "state-machine" 1*state-def ")"
state-def           = "(" state-type SP state-name SP state-body ")"
state-type          = "initial" / "state" / "final"
state-name          = symbol
state-body          = 1*state-action
state-action        = s-expr / transition
transition          = "(" "transition" SP event SP "→" SP next-state ")"
event               = s-expr
next-state          = state-name

; ==== Basic Types ====
s-expr              = atom / list
list                = "(" *s-expr ")"
atom                = symbol / string / number / boolean / nil
symbol              = identifier / special-symbol
identifier          = ALPHA *(ALPHA / DIGIT / symbol-char)
special-symbol      = "@" identifier / "?" identifier / "#" identifier
symbol-char         = "-" / "_" / "+" / "*" / "/" / "?" / "!" / 
                      "$" / "%" / "&" / "=" / "<" / ">"
string              = DQUOTE *string-char DQUOTE
string-char         = %x20-21 / %x23-7E / escape-seq
escape-seq          = "\" ("n" / "r" / "t" / "\" / DQUOTE)
number              = [sign] digits ["." digits] [exponent]
sign                = "+" / "-"
digits              = 1*DIGIT
exponent            = ("e" / "E") [sign] digits
boolean             = "t" / "true" / "nil" / "false" / "#t" / "#f"
nil                 = "nil" / "()"

; ==== Core ABNF Rules ====
ALPHA               = %x41-5A / %x61-7A
DIGIT               = %x30-39
SP                  = 1*(" " / %x09 / %x0A / %x0D)
DQUOTE              = %x22
```

This comprehensive ABNF grammar captures:

1. **Core CBCL** with all basic performatives
2. **Dialect system** with language switching and extension
3. **Planning integration** with goals, plans, and capabilities
4. **Multi-agent coordination** with teams, roles, and consensus
5. **Rich data types** including resources, money, and services
6. **Pattern matching** for queries and conditions
7. **State machines** for complex protocols
8. **Time handling** with absolute and relative specifications
9. **Metadata** with extensive keyword options
10. **Type safety** through structured representations

The grammar is designed to be both human-readable and machine-parseable, supporting the full range of agent communication patterns discussed in our examples.

### user >>>

