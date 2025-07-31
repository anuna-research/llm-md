# Multi-Transport Distributed Agent Network

This example demonstrates advanced LLM-MD agent communication across multiple transport layers using the enhanced Goblins FFI integration.

## Architecture Overview

```
┌─────────────────┐    TCP/IP     ┌─────────────────┐
│   Cloud Agent   │◄─────────────►│  Edge Gateway   │
│ @cloud-analyzer │               │   @edge-router  │
│  (AWS/GCP/etc)  │               │ (Local Network) │
└─────────────────┘               └─────────────────┘
                                           │
                                           │ Unix Socket
                                           ▼
                    ┌─────────────────────────────────────┐
                    │        Local Agent Cluster          │
                    │  @worker1    @worker2    @worker3   │
                    │ (Unix IPC for high-performance)     │
                    └─────────────────────────────────────┘
                                           │
                                           │ Tor Hidden Service
                                           ▼
                              ┌─────────────────┐
                              │ Anonymous Agent │
                              │  @researcher    │
                              │ (Privacy/Security) │
                              └─────────────────┘
                                           │
                                           │ WebSocket
                                           ▼
                              ┌─────────────────┐
                              │   Web Client    │
                              │  @web-display   │
                              │ (Browser/Dashboard) │
                              └─────────────────┘
```

## Agent Chain Definition

The following agent chain demonstrates cross-transport communication:

```
@cloud-analyzer@tcp:cloud.example.com:8080 -> 
@edge-router@tcp:localhost:8081 -> 
@worker1@unix:/tmp/agents/worker1.sock -> 
@worker2@unix:/tmp/agents/worker2.sock -> 
@researcher@tor:abc123def456.onion:80 -> 
@web-display@ws://dashboard.example.com:8080/agents
```

## Configuration

### Transport Configurations

#### 1. Cloud Agent (TCP/TLS)
```json
{
  "type": "tcp",
  "host": "0.0.0.0",
  "port": 8080,
  "tls": {
    "enabled": true,
    "cert_file": "/etc/ssl/certs/cloud-agent.crt",
    "key_file": "/etc/ssl/private/cloud-agent.key"
  },
  "auth": {
    "type": "certificate",
    "ca_file": "/etc/ssl/certs/llm-md-ca.crt"
  }
}
```

#### 2. Edge Gateway (TCP)
```json
{
  "type": "tcp", 
  "host": "192.168.1.100",
  "port": 8081,
  "firewall": {
    "allowed_hosts": ["cloud.example.com", "192.168.1.0/24"]
  }
}
```

#### 3. Local Workers (Unix Sockets)
```json
{
  "type": "unix",
  "socket_path": "/tmp/agents/worker{1,2,3}.sock",
  "permissions": "0600",
  "group": "llm-md-agents"
}
```

#### 4. Anonymous Researcher (Tor)
```json
{
  "type": "tor",
  "control_port": 9051,
  "service_name": "llm-research-agent",
  "auth_cookie": "/var/lib/tor/control_auth_cookie",
  "hidden_service": {
    "ports": [80],
    "stealth_auth": true
  }
}
```

#### 5. Web Display (WebSocket)
```json
{
  "type": "websocket",
  "host": "dashboard.example.com", 
  "port": 8080,
  "path": "/agents",
  "ssl": true,
  "cors": {
    "origins": ["https://dashboard.example.com"],
    "credentials": true
  }
}
```

## Deployment Commands

### Start Cloud Agent
```bash
# On cloud server
llm-md-enhanced expose cloud-agents.md \
  --transports tcp \
  --port 8080 \
  --config '{"tls":{"enabled":true,"cert_file":"cloud-agent.crt"}}'
```

### Start Edge Gateway
```bash
# On edge device
llm-md-enhanced expose edge-agents.md \
  --transports tcp,unix \
  --port 8081 \
  --unix-socket /tmp/agents/edge.sock
```

### Start Local Worker Cluster
```bash
# On local server
llm-md-enhanced expose worker-agents.md \
  --transports unix \
  --unix-socket /tmp/agents/worker1.sock,/tmp/agents/worker2.sock,/tmp/agents/worker3.sock
```

### Start Anonymous Researcher
```bash
# On privacy-focused server with Tor
llm-md-enhanced expose research-agents.md \
  --transports tor \
  --tor-service llm-research-agent
```

### Start Web Display
```bash
# On web server
llm-md-enhanced expose web-agents.md \
  --transports websocket \
  --port 8080 \
  --websocket-path /agents
```

## Agent Interaction Flow

### user >>>
Analyze global market trends and present findings through secure, distributed processing.

### @cloud-analyzer@tcp:cloud.example.com:8080 >>>
Initiating comprehensive market analysis using cloud-scale data processing.

Accessing real-time market feeds from:
- NYSE, NASDAQ, LSE financial data
- Global commodity pricing 
- Cryptocurrency markets
- Economic indicators from major economies

Preliminary analysis shows:
1. **Tech Sector**: AI and cloud computing stocks showing 15% growth YoY
2. **Energy**: Renewable energy investments up 32% globally
3. **Commodities**: Supply chain normalization reducing volatility
4. **Crypto**: Institutional adoption driving stability

Forwarding raw data and initial analysis to edge gateway for local processing...

**[Data transmitted via encrypted TCP/TLS to edge-router]**

### @edge-router@tcp:localhost:8081 >>>
Edge gateway received cloud analysis data. Processing regional market correlations.

Applying regional filters and local market knowledge:
- Local market conditions and regulations
- Regional economic indicators
- Currency exchange impacts
- Geopolitical risk assessments

Distributing workload across local worker cluster for parallel processing...

**[Distributing via high-performance Unix sockets to worker pool]**

### @worker1@unix:/tmp/agents/worker1.sock >>>
Worker 1: Processing North American market segment.

Analyzing:
- US Federal Reserve policy impacts
- USMCA trade agreement effects  
- Tech sector concentration in Silicon Valley
- Energy sector transitions

Key findings: Technology leadership driving growth, energy transition creating new opportunities.

**[Passing results to worker2 for integration]**

### @worker2@unix:/tmp/agents/worker2.sock >>>
Worker 2: Processing European and Asian markets.

Analyzing:
- EU regulatory environment (GDPR, AI Act impacts)
- Brexit long-term economic effects
- China's economic reopening effects
- Asian supply chain optimization

Key findings: Regulatory clarity driving EU tech investment, Asian markets showing strong recovery.

**[Consolidating with worker1 data and routing to research agent]**

### @researcher@tor:abc123def456.onion:80 >>>
Anonymous research agent conducting sensitive analysis via Tor network.

Performing confidential analysis on:
- Geopolitical risk factors
- Regulatory compliance across jurisdictions
- Competitive intelligence
- Market manipulation detection

**CONFIDENTIAL FINDINGS** (transmitted via encrypted Tor):
- Detected unusual trading patterns in 3 sectors requiring investigation
- Regulatory changes in 2 jurisdictions will impact Q4 results
- Emerging market opportunities in 5 regions with reduced political risk
- Supply chain vulnerabilities identified in critical sectors

Sanitizing sensitive data and preparing public-facing summary for web display...

**[Transmitting sanitized results via WebSocket to dashboard]**

### @web-display@ws://dashboard.example.com:8080/agents >>>
Web display agent rendering interactive dashboard for stakeholders.

## 📊 Global Market Analysis Dashboard

### Executive Summary
**Overall Market Sentiment**: POSITIVE with selective opportunities
**Risk Level**: MODERATE with manageable exposures
**Recommendation**: SELECTIVE GROWTH strategy

### Sector Analysis
| Sector | Trend | Confidence | Recommendation |
|--------|-------|------------|----------------|
| Technology | ↗️ +15% | HIGH | BUY |
| Energy (Renewable) | ↗️ +32% | HIGH | BUY |
| Healthcare | ↔️ Stable | MEDIUM | HOLD |
| Finance | ↗️ +8% | MEDIUM | BUY |
| Commodities | ↔️ Normalizing | HIGH | HOLD |

### Regional Outlook
- **North America**: Technology-driven growth, energy transition opportunities
- **Europe**: Regulatory clarity boosting investment confidence  
- **Asia-Pacific**: Strong recovery momentum, supply chain optimization
- **Emerging Markets**: Selective opportunities in 5 key regions

### Risk Factors
- ⚠️ 3 sectors showing unusual trading patterns (under investigation)
- ⚠️ Regulatory changes in 2 jurisdictions affecting Q4
- ⚠️ Supply chain vulnerabilities in critical sectors

### Investment Recommendations
1. **Technology Sector**: Maintain overweight position in AI and cloud computing
2. **Renewable Energy**: Increase allocation by 10-15%
3. **Emerging Markets**: Selective entry in identified low-risk regions
4. **Defensive Positioning**: 20% allocation to stable assets for risk management

---

**Analysis completed through secure distributed agent network**
- Cloud processing: ✅ Large-scale data analysis
- Edge computing: ✅ Regional market intelligence  
- Local cluster: ✅ High-performance parallel processing
- Anonymous research: ✅ Confidential risk assessment
- Web presentation: ✅ Interactive stakeholder dashboard

**Network Security Summary**:
- TCP/TLS encryption for cloud communications
- Unix socket IPC for high-performance local processing
- Tor hidden services for anonymous sensitive analysis
- WebSocket with CORS for secure web integration

*All agent communications verified through object capability security model*

## Performance Metrics

### Network Performance
- **Cloud ↔ Edge**: 15ms latency, 1Gbps throughput
- **Edge ↔ Workers**: <1ms latency, 10Gbps throughput  
- **Workers ↔ Tor**: 150ms latency (via Tor), 100Mbps throughput
- **Tor ↔ Web**: 80ms latency, 500Mbps throughput

### Processing Times
- Cloud analysis: 2.3 seconds
- Edge processing: 0.8 seconds
- Worker cluster: 1.2 seconds (parallel)
- Anonymous research: 4.5 seconds (Tor overhead)
- Web rendering: 0.3 seconds
- **Total pipeline**: 9.1 seconds end-to-end

### Security Features
- ✅ End-to-end encryption on all transports
- ✅ Object capability access control
- ✅ Anonymous processing for sensitive data
- ✅ Audit trail for all agent interactions
- ✅ Transport-specific security hardening

## Scaling and Monitoring

### Horizontal Scaling
```bash
# Add more cloud agents
llm-md-enhanced expose cloud-agents.md --transports tcp --port 8080,8081,8082

# Scale worker cluster  
llm-md-enhanced expose worker-agents.md --transports unix --unix-socket /tmp/agents/worker{4,5,6}.sock

# Deploy regional edge gateways
llm-md-enhanced expose edge-agents.md --transports tcp --port 8081 # US-East
llm-md-enhanced expose edge-agents.md --transports tcp --port 8082 # EU-West
llm-md-enhanced expose edge-agents.md --transports tcp --port 8083 # APAC
```

### Monitoring Commands
```bash
# Check transport health
llm-md-enhanced transports test tcp --config '{"host":"cloud.example.com","port":8080}'
llm-md-enhanced transports test tor --config '{"service":"llm-research-agent"}'

# Monitor agent performance
llm-md-enhanced monitor --vat cloud-analyzer --metrics latency,throughput,errors
llm-md-enhanced monitor --all --export prometheus
```

This example demonstrates the power of multi-transport agent networks for building secure, scalable, and performant distributed AI systems with LLM-MD.
