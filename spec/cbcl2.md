# ABNF Grammar for Common Business Communication Language (CBCL) v2.0

```abnf
; CBCL Grammar - Common Business Communication Language
; Version 2.0 - Incorporating trust boundaries and negotiation enhancements

; Top-level structure
cbcl-message    = "(" performative [SP message-attributes] ")"
performative    = gossip / message / hello / ask / share / remember / 
                  forget / propose / offer / reply / grant / deny / 
                  listen / pipe / help / time-op / cancel / update /
                  accept-proposal / reject-proposal

; Message attributes (optional)
message-attributes = *(SP attribute)
attribute       = importance-attr / uncertainty-attr / message-id-attr
importance-attr = ":importance" SP 1*3DIGIT  ; 1-100 scale
uncertainty-attr = ":uncertainty" SP number   ; 0.0-1.0 probability
message-id-attr = ":id" SP message-id

; Message performatives
gossip          = "gossip" SP gossip-target SP content SP thread-id
gossip-target   = agent-id / network-id / group-id
message         = "message" SP agent-id SP content SP thread-id
hello           = "hello"
ask             = "ask" SP tradeable  ; Now supports both resources and payments
share           = "share" SP tradeable
remember        = "remember" SP resource-id [SP content]  ; Can store data
forget          = "forget" SP resource-id

; Transaction performatives
propose         = "propose" SP offer-clause SP ask-clause
offer           = "offer" SP tradeable
offer-clause    = "(" offer ")"
ask-clause      = "(" ask ")"

; Response performatives
reply           = "reply" SP (response-type / nested-performative)
response-type   = "accept" / 
                  ("reject" [SP reason-code SP reason-text]) /
                  ("sorry" [SP reason-code SP reason-text]) /
                  ("thinking" [SP estimated-duration]) /
                  "counter"
reason-code     = 1*3DIGIT
reason-text     = string
estimated-duration = duration
nested-performative = "(" performative ")"

; Explicit proposal responses
accept-proposal = "accept-proposal" SP proposal-id [SP conditions]
reject-proposal = "reject-proposal" SP proposal-id [SP reason-text]
proposal-id     = message-id

; Modification performatives
cancel          = "cancel" SP reference-id [SP reason-text]
update          = "update" SP message-id SP cbcl-message
reference-id    = message-id / resource-id / transaction-id
transaction-id  = "@" "tx-" uuid

; Access control performatives
grant           = "grant" SP tradeable SP agent-id SP permissions-string 
                  [SP conditions]
deny            = "deny" SP tradeable SP agent-id SP permissions-string 
                  [SP conditions]
permissions-string = DQUOTE 1*permission-char DQUOTE
permission-char = "r" / "w" / "x" / "d" / "c"  ; read/write/execute/delete/create

; Conditions structure
conditions      = "(" condition-list ")"
condition-list  = condition *(SP condition)
condition       = pre-condition / post-condition / completion-condition
pre-condition   = "(" "pre-condition" SP boolean-expr ")"
post-condition  = "(" "post-condition" SP boolean-expr ")"
completion-condition = "(" "completion-condition" SP boolean-expr ")"

; Complex performatives
listen          = "listen" SP network-id SP function-ref
pipe            = "pipe" SP pipeable 1*(SP function-ref)
pipeable        = tradeable / s-expression  ; Generalized input
help            = "help" SP function-ref

; Identifiers and references
agent-id        = "@" identifier
resource-id     = "@" identifier
network-id      = "@" identifier "-network"
group-id        = "@" identifier "-group"
function-ref    = "@" identifier
thread-id       = "@" uuid
message-id      = "@" "msg-" uuid
identifier      = 1*( ALPHA / DIGIT / "-" / "_" )
uuid            = 8HEXDIG "-" 4HEXDIG "-" 4HEXDIG "-" 4HEXDIG "-" 12HEXDIG

; Values and data types
tradeable       = resource-id / payment
payment         = "$" payment-network "::" amount ["-" payment-unit]
payment-network = 1*ALPHA
amount          = 1*DIGIT ["." 1*DIGIT]
payment-unit    = "per-" 1*ALPHA  ; e.g., "per-kwh", "per-item"

; Content types
content         = s-expression / resource-id / typed-data
typed-data      = "(" "data" SP mime-type SP string ")"
mime-type       = string  ; e.g., "application/json"
s-expression    = "(" 1*element ")"
element         = atom / s-expression
atom            = identifier / number / string / keyword
keyword         = ":" identifier
number          = ["-"] 1*DIGIT ["." 1*DIGIT]
string          = DQUOTE *CHAR DQUOTE

; Time operations
time-op         = now / interval / before / after
now             = "now"
interval        = "(" "interval" SP time-expr SP time-expr ")"
before          = "(" "before?" SP time-expr ")"
after           = "(" "after?" SP time-expr ")"
time-expr       = time-literal / function-ref / "now" / arithmetic-time
time-literal    = "(" "time" SP timezone SP year SP month SP day SP hour SP minute ")"
arithmetic-time = "(" ("+" / "-") SP time-expr SP duration ")"
timezone        = 1*ALPHA
year            = 4DIGIT
month           = 2DIGIT
day             = 2DIGIT
hour            = 2DIGIT
minute          = 2DIGIT
duration        = 1*DIGIT SP time-unit
time-unit       = "seconds" / "minutes" / "hours" / "days" / "weeks" / "months" / "years"

; Boolean expressions and fact checking
boolean-expr    = simple-bool / compound-bool / agreement / fact-check
simple-bool     = "true" / "false" / before / after
compound-bool   = "(" bool-op 1*(SP boolean-expr) ")"
bool-op         = "and" / "or" / "not"

; Fact checking predicates
fact-check      = "(" fact-operator SP fact-predicate ")"
fact-operator   = "is?" / "was?" / "will-be?"
fact-predicate  = shared-fact / remembered-fact / access-fact / 
                  payment-fact / state-fact / execution-fact
shared-fact     = "(" "shared" SP tradeable ")"
remembered-fact = "(" "remembered" SP resource-id [SP content-pattern] ")"
access-fact     = "(" "has-access" SP agent-id SP tradeable SP permissions-string ")"
payment-fact    = "(" "payment-received" SP payment [SP "from" SP agent-id] ")"
state-fact      = "(" "state" SP resource-id SP state-name [SP state-value] ")"
execution-fact  = "(" "executed" SP function-ref [SP pipeable] ")"
content-pattern = string  ; Pattern matching syntax
state-name      = identifier
state-value     = atom

; Agreement operations
agreement       = "(" "agree?" SP threshold SP frequency SP agent-list ")"
threshold       = number  ; 0.0 to 1.0
frequency       = "always" / "once" / 
                  ("count" SP 1*DIGIT) / 
                  ("until" SP time-expr) /
                  ("within" SP duration)
agent-list      = "(" 1*(agent-id SP) ")"

; Core rules
SP              = %x20    ; Space
ALPHA           = %x41-5A / %x61-7A  ; A-Z / a-z
DIGIT           = %x30-39  ; 0-9
HEXDIG          = DIGIT / %x41-46 / %x61-66  ; 0-9, A-F, a-f
DQUOTE          = %x22  ; "
CHAR            = %x20-21 / %x23-7E  ; Printable ASCII except "
```

# Updated Illustrative Use Cases

## 1. Multi-Party Supply Chain Finance
```lisp
;; Supplier initiates invoice factoring with importance and ID
(propose 
  (offer @invoice-batch-2023-Q4)
  (ask $USDC::950000)
  :importance 75
  :id @msg-a1b2c3d4-1234-5678-9abc-def012345678)

;; Factor requests additional verification with time limit
(message @supplier
  (grant @credit-history @factor-ai "r"
    ((pre-condition 
      (and
        (is? (shared @invoice-batch-2023-Q4))
        (agree? 0.66 within 30 minutes (@supplier @auditor @bank))))
     (completion-condition 
      (before? (+ now 24 hours)))))
  @thread-xyz123
  :id @msg-a1b2c3d4-1234-5678-9abc-def012345679)

;; Auditor performs verification
(pipe @invoice-batch-2023-Q4 @verify-authenticity @calculate-risk-score)

;; Factor makes counter-offer with uncertainty
(reply 
  (propose 
    (offer $USDC::920000)
    (ask @invoice-batch-2023-Q4))
  :uncertainty 0.15
  :id @msg-a1b2c3d4-1234-5678-9abc-def012345680)

;; Supplier accepts with conditions
(accept-proposal @msg-a1b2c3d4-1234-5678-9abc-def012345680
  ((post-condition 
    (is? (payment-received $USDC::920000 from @factor-ai)))))
```

## 2. Autonomous Vehicle Coordination
```lisp
;; Vehicle broadcasts intent to merge with lane reservation
(gossip @highway-101-network
  ((share @vehicle-telemetry-realtime)
   (propose 
     (offer @maintain-safe-distance-3-seconds)
     (ask @lane-2-slot-1545)))
  @thread-merge-abc123
  :importance 90)

;; Nearby vehicles respond with coordinated agreement
(message @av-tesla-1234
  (grant @lane-2-slot-1545 @av-toyota-5678 "wx"
    ((pre-condition 
      (and
        (is? (shared @vehicle-telemetry-realtime))
        (is? (state @speed-differential below-5-mph))
        (agree? 1.0 once (@av-tesla-1234 @av-honda-9012))))
     (completion-condition 
      (or
        (after? (+ now 30 seconds))
        (is? (state @merge-complete true))))))
  @thread-merge-abc123)

;; Safety override with cancellation
(cancel @msg-previous-merge-request "emergency-vehicle-detected")
```

## 3. Decentralized Clinical Trial Data Sharing
```lisp
;; Research institution proposes data collaboration
(propose 
  (offer @ml-model-parkinsons-v3)
  (ask @patient-movement-data-2023)
  :id @msg-trial-prop-001)

;; Hospital sets strict privacy requirements
(reply 
  (grant @patient-movement-data-2023 @research-institute "r"
    ((pre-condition 
      (and
        (remember @privacy-config 
          ((differential-privacy-epsilon 0.1)
           (k-anonymity 5)
           (data-retention-days 90)))
        (is? (shared @irb-approval-2023-045))
        (not (is? (has-access @research-institute @patient-ids "r")))))
     (post-condition 
      (pipe @access-log @audit-trail @hospital-compliance))))
  :id @msg-trial-resp-001)

;; Automated data processing pipeline
(pipe 
  @patient-movement-data-2023 
  @remove-identifiers 
  @add-noise-differential-privacy 
  @aggregate-k-anonymity 
  @research-institute)

;; Research institute shares results back
(message @hospital-network
  (share @parkinsons-biomarkers-discovered)
  @thread-trial-001
  :importance 100)
```

## 4. Smart City Resource Allocation
```lisp
;; City emergency services request priority resources
(gossip @city-infrastructure-network
  ((propose 
    (offer @emergency-response-commitment)
    (ask @traffic-signal-priority-corridor-5))
   (share @fire-emergency-level-3))
  @thread-emergency-x1y2z3
  :importance 100)

;; Traffic system evaluates and grants temporary control
(grant @traffic-signal-control @fire-department "rwx"
  ((pre-condition 
    (and
      (is? (state @emergency-verified true))
      (agree? 0.5 within 10 seconds 
        (@traffic-ai @police-dispatch @city-ops))))
   (completion-condition 
    (or
      (after? (+ now 20 minutes))
      (is? (shared @emergency-cleared))))))

;; Autonomous vehicles receive routing updates
(pipe 
  @corridor-5-closure 
  @calculate-alternate-routes 
  @broadcast-to-vehicles 
  @log-compliance)

;; City AI optimizes and updates allocation
(update @msg-previous-grant
  (grant @traffic-signal-control @fire-department "rwx"
    ((completion-condition 
      (after? (+ now 15 minutes)))))  ; Reduced time based on progress
)
```

## 5. Decentralized Carbon Credit Trading
```lisp
;; Forest preserve offers verified carbon credits
(gossip @carbon-market-network
  ((share @carbon-sequestration-report-2023)
   (propose 
     (offer @carbon-credits-1000-tons)
     (ask $CARBON::45-per-ton)))
  @thread-carbon-sale-abc
  :id @msg-carbon-offer-001)

;; Corporation requests additional verification
(message @forest-preserve-dao
  (ask @third-party-verification)
  @thread-carbon-sale-abc)

;; Verification DAO performs consensus-based validation
(grant @satellite-imagery-2023 @verifier-network "r"
  ((pre-condition 
    (agree? 0.8 count 3 
      (@verifier-1 @verifier-2 @verifier-3 @verifier-4 @verifier-5)))))

;; Smart contract executes with escrow
(pipe 
  $CARBON::45000 
  @escrow-contract 
  @await-verification 
  @release-on-consensus)

;; Final transaction with thinking status
(reply thinking 2 hours)  ; Verification in progress

(reply 
  (accept-proposal @msg-carbon-offer-001
    ((post-condition 
      (and
        (is? (payment-received $CARBON::45000))
        (is? (executed @mint-carbon-nft @carbon-credits-1000-tons))))))
  :id @msg-carbon-accept-001)
```

## 6. Personal AI Assistant Negotiation
```lisp
;; User's AI requests service on their behalf
(message @restaurant-ai
  (propose 
    (offer @loyal-customer-history)
    (ask @table-for-4-saturday-7pm))
  @thread-reservation-123
  :id @msg-resto-request-001)

;; Restaurant AI checks availability and counters
(reply 
  (propose 
    (offer @table-for-4-saturday-8:30pm)
    (ask @deposit-50-usd))
  :uncertainty 0.1  ; Slight chance of cancellation
  :id @msg-resto-counter-001)

;; User AI checks with user's preferences
(remember @user-dining-preferences
  ((acceptable-times (after? 6:30pm) (before? 9pm))
   (max-deposit 100)
   (preferred-section patio)))

;; Negotiation continues with conditions
(reply 
  (propose 
    (offer @deposit-25-usd)
    (ask @table-for-4-saturday-8pm-patio))
  :id @msg-resto-counter-002)

;; Restaurant accepts with automatic confirmation
(accept-proposal @msg-resto-counter-002
  ((post-condition 
    (pipe @reservation-details @send-confirmation @user-calendar))))

;; Handle cancellation scenario
(cancel @tx-reservation-123 "unexpected-conflict"
  :importance 50)
```

## Key Improvements Demonstrated:

1. **Enhanced Ask/Propose**: Now properly supports asking for payments (`ask $CARBON::45-per-ton`)
2. **Rich Fact Checking**: Boolean expressions use `is?`, `was?` predicates for state verification
3. **Message IDs**: All messages can have unique IDs for updates/cancellations
4. **Structured Responses**: Reject/sorry with reason codes, thinking with duration
5. **Time Units**: Clear duration specifications (`2 hours`, `30 minutes`)
6. **Permission Granularity**: Extended permissions string (r/w/x/d/c)
7. **Network/Group Targeting**: Gossip can target networks or groups, not just agents
8. **Flexible Pipe Operations**: Can pipe payments and other tradeables, not just resources
9. **Content Storage**: Remember can store structured data
10. **Message Attributes**: Importance and uncertainty as message-level attributes

The grammar now provides a more robust foundation for complex multi-agent negotiations while maintaining backward compatibility with the original design principles.
