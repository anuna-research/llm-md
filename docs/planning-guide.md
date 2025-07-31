# LLM-MD Planning Guide

This guide explains how to create and execute plans using the LLM-MD planning system, which combines goal-regression planning with LLM inference for natural language planning.

## Overview

LLM-MD includes a sophisticated goal-regression planner that can:
- Create plans from structured action definitions
- Handle complex goals with multiple conditions
- Use variable unification for parameterized actions
- Detect and prevent circular dependencies
- Generate step-by-step execution sequences

## Basic Planner Usage

### 1. Simple Planning with `@planner:solve`

```markdown
{{@planner:solve $ "have-tea" "(set 'tap-available 'have-tea-bag)" "((hash 'name 'get-water 'preconditions 'tap-available 'effects 'have-water) (hash 'name 'boil-water 'preconditions 'have-water 'effects 'have-hot-water) (hash 'name 'steep-tea 'preconditions '(and have-hot-water have-tea-bag) 'effects 'have-tea))"}}
```

**Parameters:**
- **Goal**: `"have-tea"` - what you want to achieve
- **Initial State**: `"(set 'tap-available 'have-tea-bag)"` - current conditions
- **Actions**: List of available actions with preconditions and effects

### 2. Complex Planning with Conjunctive Goals

```markdown
{{@planner:solve $ "(and organized-code clean-tests)" "(set 'project-exists 'files-scattered)" "((hash 'name 'create-src-dir 'preconditions 'project-exists 'effects 'src-dir-exists) (hash 'name 'organize-code 'preconditions 'src-dir-exists 'effects 'organized-code) (hash 'name 'create-test-dir 'preconditions 'project-exists 'effects 'test-dir-exists) (hash 'name 'clean-tests 'preconditions 'test-dir-exists 'effects 'clean-tests))"}}
```

## Planning with Domain Files

### 1. Create Domain File (`domain.rkt`)

```racket
(hash 'actions
      (list 
        (hash 'name 'setup-environment
              'preconditions 'system-available
              'effects 'environment-ready)
        (hash 'name 'install-dependencies
              'preconditions 'environment-ready
              'effects 'dependencies-installed)
        (hash 'name 'run-tests
              'preconditions '(and dependencies-installed code-exists)
              'effects 'tests-passed)
        (hash 'name 'deploy-application
              'preconditions '(and tests-passed environment-ready)
              'effects 'application-deployed)))
```

### 2. Create Problem File (`problem.rkt`)

```racket
(hash 'initial-state (set 'system-available 'code-exists)
      'goal 'application-deployed)
```

### 3. Execute Plan

```markdown
{{@planner:create $ "domain.rkt" "problem.rkt"}}
```

## LLM-Enhanced Planning

### Using Planning Mode Directive

When you need to generate plans from natural language, you can enable planning mode:

```markdown
### Assistant {planning: true}

Please create a plan to deploy a web application from development to production.

Current situation:
- Code is in development branch
- Tests exist but haven't been run recently  
- Production environment is set up
- CI/CD pipeline exists

Goal: Successfully deploy the application to production with confidence
```

The LLM will generate a structured plan with actions, preconditions, and effects.

## Common Planning Patterns

### 1. Sequential Workflow

```markdown
# Software Development Workflow
{{@planner:solve $ "code-deployed" "(set 'requirements-defined 'dev-environment-ready)" "((hash 'name 'write-code 'preconditions 'requirements-defined 'effects 'code-written) (hash 'name 'write-tests 'preconditions 'code-written 'effects 'tests-written) (hash 'name 'run-tests 'preconditions 'tests-written 'effects 'tests-passed) (hash 'name 'deploy-code 'preconditions 'tests-passed 'effects 'code-deployed))"}}
```

### 2. Parallel Task Planning

```markdown
# System Setup with Parallel Tasks
{{@planner:solve $ "(and backend-ready frontend-ready database-ready)" "(set 'server-available 'dependencies-installed)" "((hash 'name 'setup-backend 'preconditions 'server-available 'effects 'backend-ready) (hash 'name 'setup-frontend 'preconditions 'dependencies-installed 'effects 'frontend-ready) (hash 'name 'setup-database 'preconditions 'server-available 'effects 'database-ready))"}}
```

### 3. Conditional Planning

```markdown
# Data Processing Pipeline
{{@planner:solve $ "data-processed" "(set 'raw-data-available 'processing-rules-defined)" "((hash 'name 'validate-data 'preconditions 'raw-data-available 'effects 'data-validated) (hash 'name 'clean-data 'preconditions 'data-validated 'effects 'data-cleaned) (hash 'name 'apply-rules 'preconditions '(and data-cleaned processing-rules-defined) 'effects 'rules-applied) (hash 'name 'generate-output 'preconditions 'rules-applied 'effects 'data-processed))"}}
```

## Agent-Based Planning

### Head Agent with Planning Capabilities

```markdown
### planner-agent {model: "claude-3-5-sonnet", planning: true}

You are a planning specialist. When users describe goals, create structured plans using the planner tool.

### user >>> planner-agent

I need to migrate our database from MySQL to PostgreSQL while maintaining zero downtime.

Current state:
- MySQL database is running in production
- Application can connect to both MySQL and PostgreSQL
- We have a staging environment
- Backup systems are in place

### planner-agent >>> user

I'll create a detailed migration plan for your zero-downtime database migration.

#### -- Begin Plan --
##### Goal: Migrate from MySQL to PostgreSQL with zero downtime
##### Initial State: MySQL in production, dual-connection capability, staging environment, backups available

##### Actions Available:
- **setup-postgres-staging**: Set up PostgreSQL in staging environment
  - Preconditions: staging-environment-available
  - Effects: postgres-staging-ready

- **migrate-schema**: Convert MySQL schema to PostgreSQL
  - Preconditions: postgres-staging-ready, mysql-schema-analyzed
  - Effects: postgres-schema-ready

- **setup-replication**: Set up real-time replication from MySQL to PostgreSQL
  - Preconditions: postgres-schema-ready, mysql-production-running
  - Effects: replication-active

- **test-postgres-staging**: Validate PostgreSQL performance and functionality
  - Preconditions: replication-active, test-data-available
  - Effects: postgres-validated

- **switch-traffic**: Gradually redirect application traffic to PostgreSQL
  - Preconditions: postgres-validated, monitoring-ready
  - Effects: traffic-switched

- **verify-migration**: Confirm all data and functionality works on PostgreSQL
  - Preconditions: traffic-switched
  - Effects: migration-verified

##### Execution Command:
```
{{@planner:solve $ "migration-verified" "(set 'staging-environment-available 'mysql-production-running 'mysql-schema-analyzed 'test-data-available 'monitoring-ready)" "((hash 'name 'setup-postgres-staging 'preconditions 'staging-environment-available 'effects 'postgres-staging-ready) (hash 'name 'migrate-schema 'preconditions '(and postgres-staging-ready mysql-schema-analyzed) 'effects 'postgres-schema-ready) (hash 'name 'setup-replication 'preconditions '(and postgres-schema-ready mysql-production-running) 'effects 'replication-active) (hash 'name 'test-postgres-staging 'preconditions '(and replication-active test-data-available) 'effects 'postgres-validated) (hash 'name 'switch-traffic 'preconditions '(and postgres-validated monitoring-ready) 'effects 'traffic-switched) (hash 'name 'verify-migration 'preconditions 'traffic-switched 'effects 'migration-verified))"}}
```
#### -- End Plan --
```

## Advanced Features

### 1. Variable Unification

```markdown
# Using variables in actions (experimental)
{{@planner:solve $ "all-services-deployed" "(set 'cluster-ready 'images-built)" "((hash 'name 'deploy-service 'preconditions '(and cluster-ready image-built-?service) 'effects 'service-deployed-?service))"}}
```

### 2. Plan Validation

```markdown
# Validate an existing plan
{{@planner:validate $ "((setup-env) (install-deps) (run-tests))" "tests-passed" "(set 'tests-passed 'env-setup 'deps-installed)"}}
```

### 3. Debugging Failed Plans

```markdown
# When planning fails, check:
# 1. Are all preconditions satisfiable?
# 2. Do action effects match goal requirements?
# 3. Are there circular dependencies?

{{@planner:solve $ "impossible-goal" "(set 'condition-a)" "((hash 'name 'action-1 'preconditions 'condition-b 'effects 'impossible-goal) (hash 'name 'action-2 'preconditions 'impossible-goal 'effects 'condition-b))"}}
# This will fail due to circular dependency
```

## Best Practices

### 1. **Clear Action Names**
- Use descriptive verb-noun format: `install-dependencies`, `run-tests`
- Be specific about what each action accomplishes

### 2. **Atomic Actions**
- Each action should do one well-defined thing
- Avoid actions that do multiple unrelated tasks

### 3. **Explicit Preconditions**
- Clearly state what must be true before an action can run
- Include all necessary conditions

### 4. **Meaningful Effects**
- Effects should represent the new state after action completion
- Use consistent naming conventions

### 5. **Realistic Goals**
- Goals should be achievable given the available actions
- Break complex goals into sub-goals

## Troubleshooting

### Common Issues

1. **"No plan found"**
   - Check if initial state provides path to goal
   - Verify action preconditions are satisfiable
   - Look for missing intermediate actions

2. **Circular dependencies detected**
   - Review action preconditions and effects
   - Ensure no action depends on its own result

3. **Syntax errors in action definitions**
   - Verify hash structure: `(hash 'name ... 'preconditions ... 'effects ...)`
   - Check parentheses and quotes
   - Use `(and ...)` for multiple conditions

### Getting Help

- Use `{{@planner:validate}}` to check if goals are achievable
- Enable debug logging to see planner reasoning
- Start with simple examples and build complexity gradually

## Integration with Workflows

### Example: Automated Development Pipeline

```markdown
# Complete development workflow with planning
### developer >>> ai-planner >>> executor

I need to set up a new microservice with testing and deployment.

### ai-planner

{{@planner:solve $ "(and service-tested service-deployed monitoring-setup)" "(set 'requirements-defined 'git-repo-exists 'ci-cd-available)" "((hash 'name 'scaffold-service 'preconditions 'requirements-defined 'effects 'service-scaffolded) (hash 'name 'implement-logic 'preconditions 'service-scaffolded 'effects 'logic-implemented) (hash 'name 'write-unit-tests 'preconditions 'logic-implemented 'effects 'unit-tests-written) (hash 'name 'write-integration-tests 'preconditions 'logic-implemented 'effects 'integration-tests-written) (hash 'name 'run-all-tests 'preconditions '(and unit-tests-written integration-tests-written) 'effects 'service-tested) (hash 'name 'setup-deployment 'preconditions '(and service-tested ci-cd-available) 'effects 'deployment-configured) (hash 'name 'deploy-service 'preconditions 'deployment-configured 'effects 'service-deployed) (hash 'name 'setup-monitoring 'preconditions 'service-deployed 'effects 'monitoring-setup))"}}

### executor

The planner has created an 8-step development workflow. Let me execute each step:

1. {{@file:create $ "service-template" --type=microservice}}
2. {{@code:implement $ "core business logic"}}
3. {{@test:create $ "unit tests"}}
4. {{@test:create $ "integration tests"}}
5. {{@test:run $ "all"}}
6. {{@deploy:configure $ "kubernetes"}}
7. {{@deploy:execute $ "production"}}
8. {{@monitor:setup $ "alerting and dashboards"}}
```

This planning system provides a powerful foundation for creating complex, multi-step workflows that can be executed by AI agents in LLM-MD.
