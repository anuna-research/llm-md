flowchart TB
    %% Main loop structure
    Start([Start HEAD !>> TAIL]) --> Init["Initialize Loop Environment L
    Set loop_budget (default 100)"]
    Init --> CreateIk["Create Iteration Environment Ik
    (parent = L)"]
    
    %% Iteration cycle
    CreateIk --> ExecHead[Execute HEAD in Ik]
    ExecHead --> CheckVal{Check value vk}
    CheckVal -->|"vk in {break, return, eof}"| TermLoop["Terminate Loop
    with result vk"]
    CheckVal -->|"Otherwise"| ExecTail[Execute TAIL in Ik]
    
    %% Next iteration or termination
    ExecTail --> CheckBudget{k < loop_budget?}
    CheckBudget -->|"Yes"| NextIter["k = k + 1
    Create Ik+1"]
    NextIter --> ExecHead
    CheckBudget -->|"No"| BudgetEnd["Te         rminate Loop
    with budget-exhausted"]
    
    %% Termination paths
    TermLoop --> End([End])
    BudgetEnd --> End
         
    %% eval! mechanism
    subgraph "eval! Mechanism"
        DeferCmd["Agent uses {{ eval! CMD }}"] --> QueueCmd["Add to __eval_queue in Ik
        (CMD, SRC)"]
        EvalAgent["eval! agent runs"] --> ReadQueue["1. Read __eval_queue from Ik"]
        ReadQueue --> ClearQueue[Clear the queue]
        ClearQueue --> ExecCmds[Execute commands with force flag]
        ExecCmds --> ReturnVals[Return list of values]
    end
    
    %% Connect mechanisms to main flow
    ExecHead -.->|"May defer commands"| DeferCmd
    ExecTail -.->|"If contains eval! agent"| EvalAgent
    
    %% Environment structure
    subgraph "Environment Hierarchy" 
        EnvE["Execution Environment E"]
        EnvL["Loop Environment L"]
        EnvIk["Iteration Environment Ik"]
        EnvIk1["Iteration Environment Ik+1"]
        
        EnvE --- EnvL
        EnvL --- EnvIk
        EnvL --- EnvIk1
    end
    
    %% Example chain
    subgraph "Example"
        Ex["user >>> think !>> observe >>> decide >>> eval!"]
        ExDesc["- think queues commands via {{ eval! ... }}
        - observe and decide run
        - eval! executes queued commands
        - Loop continues until break"]
    end
