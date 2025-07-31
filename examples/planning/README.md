# Planning Examples

This directory contains example planning domains and problems for the LLM-MD planner tool.

## Blocks World Domain

The classic blocks world planning domain where blocks can be stacked on each other or placed on a table.

### Files:
- `blocks-domain.rkt` - Domain definition with actions for moving, stacking, and unstacking blocks
- `blocks-problem-1.rkt` - Problem where the goal is to stack block A on block B

### Usage:
```
@planner:create examples/planning/blocks-domain.rkt examples/planning/blocks-problem-1.rkt
```

## Robot Navigation Domain

A simple robot navigation domain where a robot can move between connected rooms and manipulate objects.

### Files:
- `simple-robot-domain.rkt` - Domain with move, pickup, and drop actions
- `robot-problem-1.rkt` - Problem where robot must move a key from room1 to room2

### Usage:
```
@planner:create examples/planning/simple-robot-domain.rkt examples/planning/robot-problem-1.rkt
```

## Inline Planning Examples

You can also solve planning problems without files using the solve operation:

### Simple Goal Achievement:
```
@planner:solve "(on-table block1)" "(hash 'clear-block1 #t)" "((hash 'name 'move-to-table 'preconditions '(clear-block1) 'effects '(on-table-block1)))"
```

### Conjunctive Goals:
```
@planner:solve "(clear-table clean-room)" "(hash 'robot-ready #t)" "((hash 'name 'clean 'preconditions '(robot-ready) 'effects '(clear-table clean-room)))"
```

## Domain File Format

Domain files should be Racket hash tables with:
- `name`: String describing the domain
- `description`: Optional description
- `actions`: List of action specifications

Each action has:
- `name`: Symbol identifying the action
- `parameters`: List of parameter variables (optional)
- `preconditions`: List of conditions that must be true
- `effects`: List of effects that become true after action

## Problem File Format

Problem files should be Racket hash tables with:
- `name`: String identifying the problem
- `description`: Optional description  
- `objects`: List of objects in the domain (optional)
- `initial-state`: Hash table of initial world state
- `goal`: Goal condition or list of conditions to achieve