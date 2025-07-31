graph TD
    %% Main components
    User["User (CLI: llm-md agent ...)"] --> |"sets goal & params"| Orchestrator
    
    Orchestrator["Agent-Loop Orchestrator (agent-loop.rkt)"] --> |"manages iterations"| IterEnv
    Orchestrator --> |"executes"| Interpreter
    Orchestrator --> |"performs actions"| ActStep
    
    IterEnv["Iteration Environment (iteration-env)"] --> |"inherits from"| LoopEnv
    LoopEnv["Shared Environment (loop-env) @goal @global-state"] 
    
    Interpreter["LLM-MD Interpreter Core"] --> |"executes"| ThinkMD
    
    ThinkMD["think.md (Cognitive Cycle Definition) Defines goal & cycle"] --> |"defines cycle"| Cycle
    
    Cycle["Cycle: sense >>> propose >>> evaluate >>> select >>> act >>> learn"]
    
    Cycle --> Sense
    Cycle --> Propose
    Cycle --> Evaluate
    Cycle --> Select
    Cycle --> ActStep  
    Cycle --> Learn
    
    %% Agent files
    Sense["sense.md: Summarizes current situation Outputs: @state-summary"] <--> |"reads/writes"| IterEnv
    Propose["propose.md: Generates action candidates Outputs: @candidates"] <--> |"reads/writes"| IterEnv
    Evaluate["evaluate.md: Scores individual candidates Outputs: @scored-item"] <--> |"reads/writes"| IterEnv
    Select["select.md: Chooses best action Outputs: @selected-action"] <--> |"reads/writes"| IterEnv
    
    Learn["learn.md: Reflects on outcome Updates: @global-state Outputs: @learning-notes"] <--> |"reads/writes"| IterEnv
    
    ActStep["Action Execution (perform-act!) Executes: @selected-action Outputs: @action-result"] --> |"updates"| IterEnv
    
    Learn --> |"promotes state"| LoopEnv
    
    %% Add annotations for file operations
    Sense -. "appends output (audit trail)" .-> Sense
    Propose -. "appends output (audit trail)" .-> Propose
    Evaluate -. "appends output (audit trail)" .-> Evaluate
    Select -. "appends output (audit trail)" .-> Select
    Learn -. "appends output (audit trail)" .-> Learn
    
    %% Styling
    classDef user fill:#f5f5f5,stroke:#333,stroke-width:1px
    classDef core fill:#f9d5e5,stroke:#333,stroke-width:2px
    classDef env fill:#d5e5f9,stroke:#333,stroke-width:2px
    classDef file fill:#d5f9e5,stroke:#333,stroke-width:1px
    classDef action fill:#f9e5d5,stroke:#333,stroke-width:1px
    classDef cycle fill:#e5d5f9,stroke:#333,stroke-width:1px
    
    class User user
    class Orchestrator,Interpreter core
    class LoopEnv,IterEnv env
    class ThinkMD,Sense,Propose,Evaluate,Select,Learn file
    class ActStep action
    class Cycle cycle
