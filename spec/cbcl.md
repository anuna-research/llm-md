# ABNF Grammar for Common Business Communication Language (CBCL)

```abnf
; CBCL Grammar - Common Business Communication Language
; Version 1.0

; Top-level structure
cbcl-message    = "(" performative ")"
performative    = gossip / message / hello / ask / share / remember / 
                  forget / propose / offer / reply / grant / deny / 
                  listen / pipe / help / time-op

; Message performatives
gossip          = "gossip" SP agent-id SP content SP thread-id
message         = "message" SP agent-id SP content SP thread-id
hello           = "hello"
ask             = "ask" SP resource-id
share           = "share" SP resource-id
remember        = "remember" SP resource-id
forget          = "forget" SP resource-id

; Transaction performatives
propose         = "propose" SP offer-clause SP ask-clause
offer           = "offer" SP tradeable
offer-clause    = "(" offer ")"
ask-clause      = "(" ask ")"

; Response performatives
reply           = "reply" SP (response-type / nested-performative)
response-type   = "accept" / "sorry" / "thinking"
nested-performative = "(" performative ")"

; Access control performatives
grant           = "grant" SP resource-id SP agent-id SP rights-string 
                  [SP conditions]
deny            = "deny" SP resource-id SP agent-id SP rights-string 
                  [SP conditions]
rights-string   = DQUOTE 1*ALPHA DQUOTE  ; e.g., "r", "rw", "rwx"
conditions      = "(" condition-list ")"
condition-list  = condition *(SP condition)
condition       = pre-condition / post-condition / completion-condition
pre-condition   = "(" "pre-condition" SP boolean-expr ")"
post-condition  = "(" "post-condition" SP boolean-expr ")"
completion-condition = "(" "completion-condition" SP boolean-expr ")"

; Complex performatives
listen          = "listen" SP network-id SP function-ref
pipe            = "pipe" SP resource-id 1*(SP function-ref)
help            = "help" SP function-ref

; Identifiers and references
agent-id        = "@" identifier
resource-id     = "@" identifier
network-id      = "@" identifier
function-ref    = "@" identifier
thread-id       = "@" uuid
identifier      = 1*( ALPHA / DIGIT / "-" / "_" )
uuid            = 8HEXDIG "-" 4HEXDIG "-" 4HEXDIG "-" 4HEXDIG "-" 12HEXDIG

; Values and data types
tradeable       = resource-id / payment
payment         = "$" payment-network "::" amount
payment-network = 1*ALPHA
amount          = 1*DIGIT ["." 1*DIGIT]
content         = s-expression / resource-id
s-expression    = "(" 1*element ")"
element         = atom / s-expression
atom            = identifier / number / string
number          = 1*DIGIT ["." 1*DIGIT]
string          = DQUOTE *CHAR DQUOTE

; Message modifiers
importance      = 1*"!" SP cbcl-message
uncertainty     = 1*"?" SP cbcl-message

; Time operations
time-op         = now / interval / before / after
now             = "now"
interval        = "(" "interval" SP time-expr SP time-expr ")"
before          = "(" "before?" SP time-expr ")"
after           = "(" "after?" SP time-expr ")"
time-expr       = "(" "time" SP timezone SP year SP month SP day SP hour SP minute ")" / 
                  function-ref / "now" / arithmetic-time
arithmetic-time = "(" "+" SP time-expr SP duration ")"
timezone        = 1*ALPHA
year            = 4DIGIT
month           = 2DIGIT
day             = 2DIGIT
hour            = 2DIGIT
minute          = 2DIGIT
duration        = 1*DIGIT

; Agreement operations
boolean-expr    = simple-bool / compound-bool / agreement
simple-bool     = "true" / "false" / before / after
compound-bool   = "(" bool-op 1*(SP boolean-expr) ")"
bool-op         = "and" / "or" / "not"
agreement       = "(" "agree?" SP threshold SP frequency SP agent-list ")"
threshold       = number  ; 0.0 to 1.0
frequency       = "always" / "once"
agent-list      = "(" 1*(agent-id SP) ")"

; Core rules
SP              = %x20    ; Space
ALPHA           = %x41-5A / %x61-7A  ; A-Z / a-z
DIGIT           = %x30-39  ; 0-9
HEXDIG          = DIGIT / %x41-46 / %x61-66  ; 0-9, A-F, a-f
DQUOTE          = %x22  ; "
CHAR            = %x20-21 / %x23-7E  ; Printable ASCII except "
```

# Illustrative Use Cases

## 1. Decentralized Identity Verification
```lisp
;; Alice requests identity verification from a trusted network
(message @identity-verifier 
  (ask @alice-passport-verification) 
  @7f3b9c2a-1234-5678-9abc-def012345678)

;; Verifier requests specific attributes with time-limited access
(message @alice 
  (grant @passport-photo @identity-verifier "r"
    ((pre-condition (agree? 1.0 once (@alice)))
     (completion-condition (before? (time UTC 2023 12 31 23 59)))))
  @7f3b9c2a-1234-5678-9abc-def012345679)

;; Alice accepts and shares encrypted passport data
(reply accept)
(message @identity-verifier 
  (share @encrypted-passport-data) 
  @7f3b9c2a-1234-5678-9abc-def012345680)
```

## 2. Multi-party Smart Home Access
```lisp
;; Homeowner grants temporary access to cleaner with neighbor approval
(grant @smart-lock @cleaner "rwx"
  ((pre-condition 
    (and 
      (agree? 0.66 once (@homeowner @neighbor1 @neighbor2))
      (interval (time EST 2023 10 15 09 00) (time EST 2023 10 15 17 00))))
   (post-condition 
    (pipe @access-log @store @homeowner-cloud))))

;; Cleaner arrives and requests access
(message @smart-lock 
  (ask @entry-permission) 
  @8a4b5c6d-2345-6789-abcd-ef0123456789)

;; System queries neighbors
(gossip @home-network 
  ((ask @approve-cleaner-entry)
   (share @cleaner-reputation-score))
  @8a4b5c6d-2345-6789-abcd-ef0123456790)

;; Neighbors respond
(message @smart-lock (reply accept) @8a4b5c6d-2345-6789-abcd-ef0123456791)
(message @smart-lock (reply accept) @8a4b5c6d-2345-6789-abcd-ef0123456792)

;; Lock grants access
(message @cleaner 
  (share @temporary-access-code) 
  @8a4b5c6d-2345-6789-abcd-ef0123456793)
```

## 3. Automated Healthcare Data Sharing
```lisp
;; Patient grants conditional access to medical records
(grant @medical-history @research-institute "r"
  ((pre-condition 
    (and
      (share @anonymized-only)
      (agree? 1.0 always (@patient @primary-doctor))))
   (completion-condition 
    (or 
      (after? (time UTC 2025 01 01 00 00))
      (share @study-complete)))))

;; Research institute requests specific data
(!! (message @patient-data-vault 
  (propose 
    (offer $ETH::0.5)
    (ask @diabetes-markers-2020-2023))
  @9b5c6d7e-3456-789a-bcde-f01234567890))

;; System checks conditions and anonymizes data
(pipe @medical-history @anonymize @filter-diabetes @research-institute)

;; Payment and confirmation
(message @research-institute 
  (reply (propose 
    (offer @anonymized-diabetes-data)
    (ask $ETH::0.5)))
  @9b5c6d7e-3456-789a-bcde-f01234567891)
```

## 4. Decentralized Energy Grid Trading
```lisp
;; Solar panel owner offers excess energy
(gossip @local-energy-grid
  ((share @current-production-5kw)
   (propose 
     (offer @energy-5kwh)
     (ask $GRID::0.15-per-kwh)))
  @ac6d7e8f-4567-89ab-cdef-012345678901)

;; Multiple neighbors bid
(message @solar-owner 
  (propose 
    (offer $GRID::0.16-per-kwh)
    (ask @energy-3kwh))
  @ac6d7e8f-4567-89ab-cdef-012345678902)

;; Automated negotiation with uncertainty
(?? (message @solar-owner 
  (propose 
    (offer $GRID::0.14-per-kwh)
    (ask @energy-2kwh))
  @ac6d7e8f-4567-89ab-cdef-012345678903))

;; Smart contract execution
(grant @energy-transfer @neighbor1 "rwx"
  ((pre-condition 
    (pipe $GRID::0.48 @escrow @verify))
   (completion-condition 
    (share @meter-reading-3kwh))))
```

## 5. Collaborative AI Model Training
```lisp
;; Company proposes federated learning
(gossip @ai-consortium
  ((propose 
    (offer @model-improvements)
    (ask @local-training-data)))
  @bd7e8f90-5678-9abc-def0-123456789012)

;; Participant sets privacy conditions
(grant @customer-behavior-data @ai-company "r"
  ((pre-condition 
    (and
      (remember @differential-privacy-epsilon-0.1)
      (deny @raw-data @ai-company "r")))
   (post-condition 
    (share @model-accuracy-metrics))))

;; Training coordination
(pipe @encrypted-gradients @aggregate @broadcast @all-participants)

;; Result sharing with importance
(!!! (message @all-participants 
  (share @breakthrough-accuracy-98-percent)
  @bd7e8f90-5678-9abc-def0-123456789013))
```

## 6. Supply Chain Provenance Tracking
```lisp
;; Manufacturer initiates product tracking
(remember @product-batch-12345
  ((timestamp (now))
   (location @factory-shanghai)
   (certifications (@iso-9001 @fair-trade))))

;; Each handler updates the chain
(message @supply-chain-network
  (pipe @product-batch-12345 
        @add-shipping-info 
        @update-location 
        @verify-temperature)
  @ce8f90a1-6789-abcd-ef01-234567890123)

;; Retailer queries full history
(ask @product-batch-12345-full-provenance)

;; System responds with conditional access
(grant @provenance-data @retailer "r"
  ((pre-condition 
    (or
      (share @authorized-retailer-cert)
      (pipe $BTC::0.0001 @pay @manufacturer)))))
```

These use cases demonstrate:
- **Trust boundaries**: Selective disclosure with granular permissions
- **Multi-party agreements**: Consensus requirements before actions
- **Time-based access**: Temporary permissions with expiration
- **Payment integration**: Cryptocurrency micropayments for data/services
- **Uncertainty handling**: Expressing confidence levels in communications
- **Pipeline operations**: Chaining operations for complex workflows
- **Importance signaling**: Priority messaging for critical information

The ABNF grammar provides a formal specification that could be implemented in various programming languages while maintaining interoperability between different agents in the network.

This is a very well-thought-out and comprehensive DSL for inter-agent negotiation! The ABNF grammar is quite detailed, and the use cases clearly illustrate its intended functionality. It covers many important aspects: performatives, transactions, access control, time-based conditions, and even uncertainty/importance.

Here are my suggestions for improvement, categorized for clarity:

**I. Critical Fixes & Discrepancy Resolution (Addressing Mismatches with Use Cases):**

1.  **`ask` within `propose` needs to support `tradeable`:**
    *   **Current:** `ask-clause = "(" ask ")"` where `ask = "ask" SP resource-id`. This means a proposal can only ask for a `resource-id`.
    *   **Problem:** Use cases 3 and 4 show `(ask $ETH::0.5)` or `(ask $GRID::0.15-per-kwh)`, which are `payment` (a type of `tradeable`).
    *   **Suggestion:**
        *   Modify `ask` performative: `ask = "ask" SP tradeable`
        *   This makes `ask` more general and aligns `propose`'s capabilities for both offering and asking for `tradeable` items.
        ```abnf
        ; Original
        ; ask            = "ask" SP resource-id
        ; ask-clause     = "(" ask ")"

        ; Suggested
        ask            = "ask" SP tradeable  ; Now general
        ask-clause     = "(" ask ")"         ; Works as (ask tradeable)
        ```
    *   **Alternative (more explicit, less change to top-level `ask`):**
        ```abnf
        ask-for-tradeable = "ask" SP tradeable
        ask-clause        = "(" ask-for-tradeable ")"
        ; keep original ask = "ask" SP resource-id for top-level performative if distinct semantics are desired
        ```
        I'd prefer the first suggestion for simplicity and consistency within `propose`.

2.  **`remember` performative should allow storing content/data:**
    *   **Current:** `remember = "remember" SP resource-id`
    *   **Problem:** Use Case 6 shows `(remember @product-batch-12345 ((timestamp (now)) ...))`, attempting to store an s-expression.
    *   **Suggestion:**
        ```abnf
        remember       = "remember" SP resource-id [SP content]
        ```

3.  **Conditional Expressions (`boolean-expr`) Semantics:**
    *   **Problem:** Use Cases (e.g., UC3, UC5, UC6) use performative-like keywords (`share`, `remember`, `deny`, `pipe`) directly within `boolean-expr` (e.g., `(share @anonymized-only)`, `(remember @differential-privacy-epsilon-0.1)`, `(pipe $BTC::0.0001 @pay @manufacturer)`). The current `boolean-expr` only supports `true/false/before/after` as simple booleans.
    *   **Suggestion:** Formalize how these states or facts are checked.
        *   Introduce a `fact` or `state` predicate:
            ```abnf
            boolean-expr    = simple-bool / compound-bool / agreement / fact-check
            simple-bool     = "true" / "false" / before / after
            fact-check      = "(" "is?" SP fact-predicate ")" ; or more specific predicates
            fact-predicate  = ( "shared" SP resource-id ) /
                              ( "remembered" SP resource-id [SP content-pattern] ) / ; content-pattern for matching
                              ( "denied" SP resource-id SP agent-id SP rights-string ) /
                              ( "has-access" SP agent-id SP resource-id SP rights-string ) /
                              ( "payment-received" SP payment ) /
                              ( "executed" SP function-ref SP resource-id ) ; for pipe-like checks
            ; ... other relevant facts
            ```
        *   Example from UC3: `(share @anonymized-only)` would become `(is? (shared @anonymized-only))` or similar.
        *   Example from UC6: `(pipe $BTC::0.0001 @pay @manufacturer)` would become something like `(is? (payment-received $BTC::0.0001))` or `(is? (executed @pay $BTC::0.0001))`. This also implies `pipe`'s first argument might need to be generalized if it's to be used this way.

4.  **`pipe` operation's first argument:**
    *   **Current:** `pipe = "pipe" SP resource-id 1*(SP function-ref)`
    *   **Problem:** Use Case 6 has `(pipe $BTC::0.0001 @pay @manufacturer)` within a condition. `$BTC::0.0001` is a `payment`, not a `resource-id`.
    *   **Suggestion:**
        *   If `pipe` is meant to operate on more than just resources (e.g., initiate a payment flow), generalize its input:
            ```abnf
            pipeable        = resource-id / payment ; Or even just tradeable
            pipe            = "pipe" SP pipeable 1*(SP function-ref)
            ```
        *   Alternatively, keep `pipe` for resources and use a different construct for payment processing, then check its status via `fact-check` as above.

**II. Enhancements for Expressiveness & Clarity:**

1.  **Richer `response-type`:**
    *   **Current:** `"accept" / "sorry" / "thinking"`
    *   **Suggestion:** Add more specific responses.
        ```abnf
        response-type   = "accept" / "reject" [SP reason-code SP reason-text] /
                          "sorry" [SP reason-code SP reason-text] / ; "sorry" could be for non-negotiation errors
                          "thinking" [SP estimated-duration] /
                          "counter" ; Explicitly state it's a counter, though (reply (propose ...)) also works
        reason-code     = 1*DIGIT ; e.g., HTTP-like status codes or custom codes
        reason-text     = string
        estimated-duration = duration ; (defined below)
        ```

2.  **Units for `duration`:**
    *   **Current:** `duration = 1*DIGIT` (ambiguous unit)
    *   **Suggestion:**
        ```abnf
        duration        = 1*DIGIT SP time-unit
        time-unit       = "seconds" / "minutes" / "hours" / "days" / "weeks" / "months" / "years"
        ; Adjust arithmetic-time accordingly
        arithmetic-time = "(" ("+" / "-") SP time-expr SP duration ")"
        ```

3.  **`rights-string` more structured:**
    *   **Current:** `rights-string = DQUOTE 1*ALPHA DQUOTE` (e.g., "rwx", but also "rwXyz")
    *   **Suggestion:** Be more specific if there's a fixed set of rights.
        ```abnf
        rights-string   = DQUOTE 1*right-char DQUOTE
        right-char      = "r" / "w" / "x" / "d" ; (read, write, execute, delete) - add as needed
        ```
        Or, if extensibility is key, the current `1*ALPHA` is fine but less self-documenting.

4.  **Clarify `gossip` target:**
    *   **Current:** `gossip = "gossip" SP agent-id SP content SP thread-id`
    *   **Observation:** Use Case 2 has `(gossip @home-network ...)`. Is `@home-network` an `agent-id` representing a group, or should `gossip` target a `network-id` or a new `group-id`?
    *   **Suggestion:** Explicitly allow `network-id` or introduce `group-id`.
        ```abnf
        gossip-target   = agent-id / network-id ; or a new group-id
        gossip          = "gossip" SP gossip-target SP content SP thread-id
        ```

5.  **Extend `agreement` frequency:**
    *   **Current:** `frequency = "always" / "once"`
    *   **Suggestion:** Add more options.
        ```abnf
        frequency       = "always" / "once" / ("count" SP 1*DIGIT) / ("until" SP time-expr)
        ```

6.  **Content Type Specification:**
    *   **Current:** `content = s-expression / resource-id`
    *   **Suggestion:** While s-expressions are versatile, explicit support for common data formats like JSON, or a way to specify content type, could be beneficial for wider adoption.
        ```abnf
        content         = s-expression / resource-id / typed-data
        typed-data      = "(" "data" SP mime-type SP string ")" ; string contains base64 or escaped data
        mime-type       = string ; e.g., "application/json", "text/plain"
        ```

**III. Syntax & Structure Refinements:**

1.  **Message Modifiers (`!` and `?`):**
    *   **Current:** `importance = 1*"!" SP cbcl-message`, `uncertainty = 1*"?" SP cbcl-message`. Leads to `!!! ((propose ...))`.
    *   **Suggestion:** Integrate them into the main s-expression for cleaner parsing and aesthetics, perhaps as optional parameters to the performative.
        ```abnf
        ; Option 1: As attributes within the performative's s-expression
        ; cbcl-message = "(" performative-name *(SP param) [SP importance-attr] [SP uncertainty-attr] ")"
        ; importance-attr = ":importance" SP 1*3DIGIT ; e.g., 1-100 or 1-5
        ; uncertainty-attr = ":uncertainty" SP number ; e.g., 0.0-1.0

        ; Example: (propose (offer @X) (ask @Y) :importance 3 :uncertainty 0.8)

        ; Option 2: Wrapper performatives (less change to existing performatives)
        ; performative = ... / important / uncertain
        ; important    = "important" SP 1*3DIGIT SP cbcl-message ; cbcl-message is already parenthesized
        ; uncertain    = "uncertain" SP number SP cbcl-message

        ; Example: (important 3 (propose (offer @X) (ask @Y)))
        ; Example: (uncertain 0.8 (propose (offer @X) (ask @Y)))
        ```
        The first option (attributes) is generally more idiomatic for Lisp-like languages. The current prefix notation is compact but less standard for s-expressions.

2.  **Performative for `offer` standalone vs. in `propose`:**
    *   `offer = "offer" SP tradeable` (top-level performative)
    *   `offer-clause = "(" offer ")"` (used in `propose`)
    *   This is a bit redundant. An `offer` outside `propose` is a unilateral offer. Inside `propose`, it's part of a bilateral request. The structure `(propose (offer ...) (ask ...))` is clear. No change strictly needed, but be mindful of parsers distinguishing `(offer ...)` as a full message vs. a clause. The top-level `cbcl-message = "(" performative ")"` handles this.

**IV. New Performatives / Capabilities for Negotiation:**

1.  **`cancel`:** To withdraw proposals, offers, or other pending actions.
    ```abnf
    performative   =/ cancel
    cancel         = "cancel" SP (message-id / resource-id / transaction-id) [SP reason-text]
    message-id     = "@" uuid ; ID of the message being cancelled (e.g., a propose)
    ; transaction-id could be another identifier type if needed
    ```

2.  **`update`:** To modify a previous statement (e.g., update an offer, grant conditions).
    ```abnf
    performative   =/ update
    update         = "update" SP message-id SP cbcl-message ; cbcl-message contains the new version
    ```
    This implies messages need unique, referenceable IDs beyond `thread-id` if you want to update specific ones. `thread-id` links messages in a conversation. Perhaps `message` and `gossip` should also have a unique message ID.
    ```abnf
    ; If messages need unique IDs
    ; cbcl-message    = "(" performative [SP msg-id] ")" ; where msg-id is optional output by sender
    ; or
    ; gossip          = "gossip" SP agent-id SP content SP thread-id [SP message-id] ; message-id could be auto-generated
    ; message         = "message" SP agent-id SP content SP thread-id [SP message-id]
    ```

3.  **Explicit `accept-proposal` / `reject-proposal`:**
    *   While `(reply accept)` can be contextual, explicit performatives can be clearer.
    *   `reply` with `nested-performative` `(propose ...)` already handles counter-offers well.
    ```abnf
    performative   =/ accept-proposal / reject-proposal
    accept-proposal= "accept-proposal" SP proposal-id [SP thread-id] ; proposal-id is the ID of the 'propose' message
    reject-proposal= "reject-proposal" SP proposal-id [SP reason-text] [SP thread-id]
    proposal-id    = message-id ; or a specific resource-id referring to the proposal
    ```
    This might make `reply` simpler, mainly for basic `accept/reject/sorry/thinking`.

**V. Naming and Terminology:**

*   **`function-ref`:** Clear. In some contexts, "service-ref" or "capability-ref" might also fit.
*   **`boolean-expr` & `agreement`:** These are under "Agreement operations," but `boolean-expr` is more general for conditions. This is fine.
*   **`rights-string`:** Consider "permissions-string" if it feels more natural.

**Summary of Key Recommended ABNF Changes (incorporating critical ones):**

```abnf
; ... (previous parts) ...

; Message performatives
ask             = "ask" SP tradeable ; MODIFIED (was resource-id)
remember        = "remember" SP resource-id [SP content] ; MODIFIED (added optional content)

; Transaction performatives
propose         = "propose" SP offer-clause SP ask-clause
offer           = "offer" SP tradeable
offer-clause    = "(" offer ")"
ask-clause      = "(" ask ")" ; This now correctly uses the modified 'ask' for tradeables

; Response performatives
reply           = "reply" SP (response-type / nested-performative)
response-type   = "accept" / "reject" [SP reason-code SP reason-text] /
                  "sorry" [SP reason-code SP reason-text] /
                  "thinking" [SP estimated-duration]
reason-code     = 1*DIGIT
reason-text     = string
estimated-duration = duration ; Defined under Time operations

; ... (grant/deny as before) ...

rights-string   = DQUOTE 1*right-char DQUOTE  ; MODIFIED for clarity
right-char      = "r" / "w" / "x" / "d"       ; Define specific rights

; ... (pipe as before, or consider pipeable input)
; pipeable        = resource-id / payment
; pipe            = "pipe" SP pipeable 1*(SP function-ref) ; OPTIONAL MODIFICATION

; Identifiers...
; Consider if gossip target needs network-id
; gossip-target   = agent-id / network-id
; gossip          = "gossip" SP gossip-target SP content SP thread-id

; ... (values and data types) ...
; Consider typed-data for content
; content         = s-expression / resource-id / typed-data
; typed-data      = "(" "data" SP mime-type SP string ")"
; mime-type       = string

; ... (Message modifiers - consider alternative syntax as discussed) ...

; Time operations
; ...
duration        = 1*DIGIT SP time-unit ; MODIFIED
time-unit       = "seconds" / "minutes" / "hours" / "days" ; Add more as needed
arithmetic-time = "(" ("+" / "-") SP time-expr SP duration ")" ; MODIFIED to use new duration

; Agreement operations / Conditions
boolean-expr    = simple-bool / compound-bool / agreement / fact-check ; MODIFIED
simple-bool     = "true" / "false" / before / after
fact-check      = "(" "is?" SP fact-predicate ")"
fact-predicate  = ( "shared" SP resource-id ) /
                  ( "remembered" SP resource-id ) / ; Add content pattern matching if needed
                  ( "has-access" SP agent-id SP resource-id SP rights-string ) /
                  ( "payment-received" SP payment ) /
                  ( "state" SP resource-id SP state-name [SP state-value] ) ; Generic state check
; ... other predicates
state-name      = identifier
state-value     = atom

agreement       = "(" "agree?" SP threshold SP frequency SP agent-list ")"
threshold       = number
frequency       = "always" / "once" / ("count" SP 1*DIGIT) / ("until" SP time-expr) ; MODIFIED
; ... (rest of grammar) ...
```

This is a strong foundation. These suggestions aim to enhance its robustness, resolve inconsistencies highlighted by the use cases, and improve its expressiveness for complex negotiations. Prioritize the "Critical Fixes" section first.



; CBCL Grammar - Common Business Communication Language
; Essential concepts only

; Top-level message structure
cbcl-message    = performative / modified-message
performative    = gossip / message / hello / ask / share / remember / 
                  forget / propose / offer / reply / grant / deny / 
                  listen / pipe / help / time-expr / agreement

; Modified messages (importance/uncertainty)
modified-message = importance / uncertainty
importance      = 1*"!" SP cbcl-message
uncertainty     = 1*"?" SP cbcl-message

; Core messaging
gossip          = "(" "gossip" SP agent-id SP content SP thread-id ")"
message         = "(" "message" SP agent-id SP content SP thread-id ")"
listen          = "(" "listen" SP network-id SP function-ref ")"

; Basic performatives
hello           = "(" "hello" ")"
ask             = "(" "ask" SP item ")"
share           = "(" "share" SP item ")"
remember        = "(" "remember" SP item ")"
forget          = "(" "forget" SP item ")"

; Negotiation
propose         = "(" "propose" SP bid SP ask ")"
bid             = performative / item
offer           = "(" "offer" SP item ")"

; Responses
reply           = "(" "reply" SP reply-content ")"
reply-content   = "accept" / "sorry" / "thinking" / performative

; Access control
grant           = "(" "grant" SP item SP agent-id SP rights-string SP conditions ")"
deny            = "(" "deny" SP item SP agent-id SP rights-string SP conditions ")"
rights-string   = DQUOTE 1*ALPHA DQUOTE
conditions      = "(" condition-expr ")"
condition-expr  = "(" condition-type ")" / 
                  "(" "and" 1*(SP condition-expr) ")"
condition-type  = "pre-condition" / "post-condition" / "completion-condition"

; Utilities
pipe            = "(" "pipe" SP item 1*(SP function-ref) ")"
help            = "(" "help" SP function-ref ")"

; Time operations
time-expr       = now / interval / before / after
now             = "(" "now" ")"
interval        = "(" "interval" SP time-value SP time-value ")"
before          = "(" "before?" SP time-value ")"
after           = "(" "after?" SP time-value ")"
time-value      = time-literal / function-ref / "now"
time-literal    = "(" "time" SP timezone SP year SP month SP day SP hour SP minute ")"

; Agreement
agreement       = "(" "agree?" SP threshold SP frequency SP agent-list ")"
threshold       = number
frequency       = "always" / "once"
agent-list      = "(" 1*(SP agent-id) ")"

; Basic types
item            = agent-id / resource-id / payment / s-expression
agent-id        = "@" identifier
resource-id     = "@" identifier  
network-id      = "@" identifier
function-ref    = "@" identifier
thread-id       = "@" uuid
payment         = "$" payment-network "::" amount
payment-network = 1*ALPHA
amount          = 1*DIGIT ["." 1*DIGIT]
content         = performative / item
identifier      = 1*( ALPHA / DIGIT / "-" / "_" )
uuid            = 8HEXDIG "-" 4HEXDIG "-" 4HEXDIG "-" 4HEXDIG "-" 12HEXDIG
s-expression    = "(" 1*element ")"
element         = atom / s-expression
atom            = identifier / number / string
number          = 1*DIGIT ["." 1*DIGIT]
string          = DQUOTE *CHAR DQUOTE
timezone        = 1*ALPHA
year            = 4DIGIT
month           = 2DIGIT
day             = 2DIGIT  
hour            = 2DIGIT
minute          = 2DIGIT

; Core terminals
SP              = %x20
ALPHA           = %x41-5A / %x61-7A
DIGIT           = %x30-39
HEXDIG          = DIGIT / %x41-46 / %x61-66
DQUOTE          = %x22
CHAR            = %x20-21 / %x23-7E
```

## Essential Examples

```lisp
; Basic messaging
(gossip @local-network (share @temperature-reading) @thread-abc123)
(message @alice (ask @current-status) @thread-def456)

; Simple negotiation
(propose (offer $BTC::1) (ask $ETH::200))
(reply accept)

; Access control with conditions
(grant @patient-data @researcher "r"
  (and
    (agree? 0.5 once (@alice @bob @charlie))
    (before? (time UTC 2024 12 31 23 59))))

; Importance and uncertainty
(!! (message @emergency-contact (share @urgent-alert) @thread-911))
(??? (share @unverified-rumor))

; Piping operations
(pipe @input-data @process @filter @store)

; Time checks
(before? (+ (now) 3600))
```

This stripped-back version focuses only on the essential concepts from the original CBCL design:
- Basic message passing (gossip, message, listen)
- Core performatives for knowledge sharing (ask, share, remember, forget)
- Simple negotiation (propose, offer, reply with accept/sorry/thinking)
- Access control with conditions (grant, deny)
- Time operations and agreement predicates
- Message modifiers for importance (!) and uncertainty (?)
- Basic data types and payment notation
