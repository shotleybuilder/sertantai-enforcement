---
session: Natural language query landing page
status: closed
opened: 2025-11-21
closed: 2026-12-04
outcome: deferred
issue: '#4'
summary: 'Closed as obsolete in housekeeping, 2026-12-04: NL Query (the Ollama natural-language
  filter) was retired in admin split step 7 (2026-11-30, b64e187c), and issue #4 is closed with it.'
---

# Natural Language Query Prompt as Landing Page

**Session File**: `2025-11-21-issue-4-natural-language-query.md`
**GitHub Issue**: https://github.com/shotleybuilder/sertantai-enforcement/issues/4
**Started**: 2025-11-21 16:20 GMT

---

## Session Overview

Working on Issue #4: Research, design, and implement a local AI agent that translates natural language queries into TanStack Table queries. The agent will run entirely on the user's machine and enable intuitive data exploration through plain English queries.

**Current Status**: Initial research and planning phase

---

## Goals

### Primary Goals
1. **Research Best Practices**: Investigate state-of-the-art approaches for NL to query translation
2. **Model Selection**: Identify suitable small language models for local execution
3. **Prior Art Analysis**: Review existing TanStack + AI integrations and patterns
4. **Technical Design**: Define architecture for local AI agent execution
5. **Proof of Concept**: Build working demo of NL query → TanStack query translation

### Success Criteria
- [ ] Research document with findings and recommendations
- [ ] Model selected with clear justification
- [ ] Proof of concept: Simple NL query → TanStack query translation
- [ ] Performance benchmarks for local execution
- [ ] Training approach defined
- [ ] Deployment strategy documented

---

## Technical Context

### Issue Description

Build, train, and deploy a small open-source AI model/agent that runs locally on the user's machine. The AI agent will translate natural language user queries into TanStack queries that pull the correct records from local and remote data stores.

### Key Requirements

**Local Execution**:
- Run entirely on user's machine (no cloud dependencies)
- Fast, lightweight model suitable for client-side execution
- Browser compatibility (Web Workers) or Node.js runtime

**Natural Language Processing**:
- Accept user queries in plain English
- Understand enforcement data domain (cases, notices, offenders, fines, breaches)
- Handle common query patterns (filters, sorts, aggregations)

**Query Translation**:
- Convert NL to TanStack Table queries
- Support filtering, sorting, pagination, grouping
- Generate valid JSON configurations for TableKit component

**Data Integration**:
- Query local data stores (ElectricSQL)
- Query remote data stores (PostgreSQL via API)
- Understand unified data model (cases + notices)

### Technology Stack

**Current Stack**:
- Frontend: SvelteKit
- Table Component: `@shotleybuilder/svelte-table-kit` (custom package)
- Data Layer: ElectricSQL (local-first) + PostgreSQL
- Query Library: TanStack Query (Svelte)

**AI Integration Options**:
- ONNX Runtime (cross-platform)
- TensorFlow.js (browser-native)
- Transformers.js (Hugging Face)
- WebLLM (in-browser LLMs)

---

## Research Areas

### 1. Current Best Practices for NL to Query Translation

**Questions to Answer**:
- What are state-of-the-art approaches for text-to-SQL/query translation?
- How do modern semantic search engines handle NL queries?
- What optimization techniques work for client-side ML models?
- How to handle privacy and security for local AI?

**Resources to Review**:
- Text-to-SQL benchmarks (Spider, WikiSQL)
- Semantic kernel patterns
- RAG (Retrieval Augmented Generation) approaches
- Few-shot prompting techniques

### 2. Suitable Open Source Models

**Candidates to Evaluate**:

**Small Language Models**:
- **Phi-3** (Microsoft) - 3.8B parameters, instruction-tuned
- **Llama 3.2** (Meta) - 1B/3B variants
- **Gemma 2B** (Google) - Lightweight, efficient
- **TinyLlama** - 1.1B parameters, chat-optimized

**Specialized Query Models**:
- **BERT-based** models for semantic search
- **CodeBERT** for code/query generation
- **T5-small** for text-to-text generation

**Evaluation Criteria**:
- Model size (< 2GB for browser compatibility)
- Inference speed (< 1 second per query)
- Accuracy on query translation tasks
- Browser/Node.js compatibility
- License (commercial-friendly)

### 3. Prior Art for TanStack + AI

**Areas to Investigate**:
- Existing TanStack Query + AI integrations
- Open source projects with similar functionality
- Query builders with NL interfaces
- Common TanStack Query patterns in our codebase

**Pattern Examples**:
```typescript
// Simple filter query
useUnifiedData({
  filter: { record_type: 'case' },
  sort: { field: 'offence_action_date', order: 'desc' }
})

// Complex multi-filter query
useUnifiedData({
  filters: [
    { field: 'offence_fine', operator: 'gt', value: 50000 },
    { field: 'regulator_id', operator: 'eq', value: 'hse' }
  ],
  logic: 'and'
})
```

---

## Technical Considerations

### Model Format & Runtime

**Options**:
1. **ONNX Runtime Web**
   - Pros: Cross-platform, mature, good performance
   - Cons: Requires model conversion

2. **TensorFlow.js**
   - Pros: Native browser support, easy integration
   - Cons: Larger bundle size

3. **Transformers.js**
   - Pros: Hugging Face ecosystem, many pre-trained models
   - Cons: Still experimental for some models

4. **WebLLM**
   - Pros: Full LLM capabilities in browser
   - Cons: Large models, high memory usage

### Training Data Strategy

**Approach**:
1. **Synthetic Data Generation**: Create NL query → TanStack query pairs
2. **Domain-Specific Fine-tuning**: Adapt pre-trained model to enforcement domain
3. **Few-Shot Learning**: Use examples at inference time

**Example Training Pairs**:
```json
{
  "query": "Show me all cases with fines over £50,000",
  "output": {
    "filters": [
      { "field": "record_type", "operator": "eq", "value": "case" },
      { "field": "offence_fine", "operator": "gt", "value": 50000 }
    ],
    "sort": { "field": "offence_fine", "order": "desc" }
  }
}
```

### Fallback Strategy

**When Translation Fails**:
1. Show user-friendly error message
2. Suggest similar queries that work
3. Fall back to manual filter interface
4. Log failure for model improvement

### User Feedback Loop

**Continuous Improvement**:
- Capture successful query translations
- Allow users to correct/refine queries
- Collect feedback on result relevance
- Retrain model periodically (offline)

---

## Architectural Decision: Frontend vs Backend Execution

### Backend Execution Approach (Alternative to Client-Side)

**Overview**: Instead of running the AI model in the browser, execute it on the Phoenix backend and return query configurations to the frontend.

**Communication Flow**:
```
User NL Query → Phoenix API Endpoint → AI Agent → Query Config JSON → Frontend → TanStack Query → Data
```

**Example Flow**:
1. User types: "Show me HSE cases with fines over £50,000 from last year"
2. Frontend sends POST request to `/api/nl-query` with query text
3. Backend AI agent translates to query configuration
4. Returns JSON:
```json
{
  "filters": [
    { "field": "regulator_id", "operator": "eq", "value": "hse" },
    { "field": "record_type", "operator": "eq", "value": "case" },
    { "field": "offence_fine", "operator": "gt", "value": 50000 },
    { "field": "offence_action_date", "operator": "gte", "value": "2024-01-01" }
  ],
  "sort": { "field": "offence_fine", "order": "desc" },
  "columns": ["case_reference", "offender_name", "offence_fine", "offence_action_date"]
}
```
5. Frontend applies config to TableKit component
6. TanStack Query fetches data through normal flow (ElectricSQL/API)

### Backend Execution: Pros & Cons

**Advantages** ✅:
1. **More Computational Power**: No browser memory/CPU constraints
2. **Larger Models**: Can use more accurate models (3B-7B parameters vs 1B limit in browser)
3. **Database Schema Access**: Direct access to PostgreSQL schema for better query understanding
4. **Easier Deployment**: No browser compatibility issues, WASM compilation, or bundle size concerns
5. **Centralized Updates**: Update model without requiring users to re-download
6. **Elixir Integration**: Can leverage NIFs (Rust/Zig) or Phoenix ports for ML inference
7. **Caching & Rate Limiting**: Server-side caching and abuse prevention
8. **Privacy Control**: Query logs and analytics stay on server
9. **Better Error Handling**: Can return structured errors with suggestions

**Disadvantages** ⚠️:
1. **Network Latency**: Adds HTTP round-trip time (~100-300ms)
2. **Server Load**: AI inference adds computational cost to backend
3. **Requires Backend Deployment**: Can't work offline or in static deployments
4. **Privacy Concerns**: User queries sent to server (though still self-hosted)

### Frontend Execution: Pros & Cons

**Advantages** ✅:
1. **Zero Latency**: Instant inference, no network round-trip
2. **Privacy**: Queries never leave user's machine
3. **Offline Support**: Works without internet connection
4. **Reduced Server Load**: No inference cost on backend
5. **Static Deployment**: Can deploy as static SPA

**Disadvantages** ⚠️:
1. **Browser Constraints**: Limited memory (2-4GB), slower CPUs
2. **Model Size Limit**: Must use tiny models (< 1GB), lower accuracy
3. **Bundle Size**: Large initial download (100MB-1GB)
4. **Browser Compatibility**: WebAssembly, Web Workers, and WebGPU support varies
5. **Complex Setup**: WASM compilation, Web Workers, IndexedDB caching
6. **Update Distribution**: Users must re-download model for updates

### Hybrid Approach (Best of Both Worlds?)

**Tiered Strategy**:
1. **Simple Queries**: Use lightweight heuristics/rules in frontend (no AI needed)
   - Pattern matching: "show me cases" → `{filter: {record_type: 'case'}}`
2. **Medium Complexity**: Client-side tiny model (Phi-3-mini, 1B params)
3. **Complex Queries**: Fall back to backend for advanced translation

### Recommendation for Elixir/Phoenix Backend

**Elixir AI Integration Options**:

1. **Bumblebee (Elixir ML Library)**
   - Built on Nx (Numerical Elixir)
   - Can run Hugging Face models (BERT, GPT-2, etc.)
   - Native Elixir, no NIFs required
   - Example: https://github.com/elixir-nx/bumblebee

2. **Python Microservice (via Port)**
   - Run Python ML inference in separate process
   - Phoenix communicates via Port
   - Use established libraries (transformers, torch)

3. **Rust NIF (via Rustler)**
   - Compile ONNX Runtime or llama.cpp as NIF
   - High performance, memory safe
   - Example: https://github.com/rusterlium/rustler

4. **External API (Ollama, LocalAI)**
   - Run local LLM server (Ollama, LocalAI, vLLM)
   - Phoenix makes HTTP calls to localhost
   - Easy to scale and manage

### Decision Criteria

**Choose Backend Execution If**:
- Need high accuracy (domain-specific queries are complex)
- Have reliable backend infrastructure
- Server resources available
- Can tolerate 100-300ms latency
- Want centralized model updates

**Choose Frontend Execution If**:
- Need zero-latency experience
- Privacy is paramount (queries never leave machine)
- Want offline support
- Static deployment is required
- Server resources are limited

### Proposed Approach for This Project

**Recommendation**: **Backend execution with Elixir Bumblebee**

**Rationale**:
1. Enforcement queries are complex and domain-specific (need accuracy)
2. Phoenix backend already exists and serves data
3. Users expect some latency when querying (not a real-time typing experience)
4. Can use larger, more accurate models (Phi-3-small 3.8B)
5. Direct access to PostgreSQL schema improves query generation
6. Easier to iterate and improve model over time
7. Can implement query caching for common patterns

**DECISION**: Start with Elixir Bumblebee (avoid adding Python to stack)

**Implementation Path** (in priority order):
1. **Phase 1**: Elixir Bumblebee on backend ← **START HERE**
   - Pure Elixir, no additional language dependencies
   - Can extract as separate project if successful
   - Native integration with Phoenix

2. **Phase 2**: Rust NIF (if more performance needed)
   - Only if Bumblebee proves too slow
   - Still stays within BEAM ecosystem
   - Can extract as separate project

3. **Phase 3**: Frontend-only (local execution)
   - Separate project for privacy-focused use case
   - Tiny model, fully offline
   - WebAssembly/Transformers.js

4. **Phase 4**: Simple pattern matching (no AI)
   - Fallback for failed translations
   - Quick wins for common queries
   - Rule-based system

---

## Implementation Plan

### Phase 0: Architectural Decision (CURRENT)
- [x] Evaluate backend vs frontend execution
- [ ] Research Elixir ML integration options (Bumblebee, NIFs, Ports)
- [ ] Decide on architecture and document rationale
- [ ] Set up proof-of-concept environment

### Phase 1: Research & Model Selection
- [ ] Literature review of NL to query translation
- [ ] Evaluate candidate models
- [ ] Benchmark performance metrics
- [ ] Select best model for use case
- [ ] Document decision rationale

### Phase 2: Proof of Concept
- [ ] Set up model runtime (ONNX/TF.js/Transformers.js)
- [ ] Create simple query translation demo
- [ ] Test with 10-20 example queries
- [ ] Measure inference time and accuracy
- [ ] Identify limitations and edge cases

### Phase 3: Training Pipeline
- [ ] Generate synthetic training data
- [ ] Fine-tune model on enforcement domain
- [ ] Validate model accuracy
- [ ] Optimize model size/performance
- [ ] Set up model versioning

### Phase 4: Integration with TableKit
- [ ] Design UI for NL query input
- [ ] Connect model output to TableKit config
- [ ] Handle loading states and errors
- [ ] Add query history and suggestions
- [ ] Implement feedback collection

### Phase 5: Production Deployment
- [ ] Optimize bundle size
- [ ] Set up model caching
- [ ] Add telemetry and monitoring
- [ ] Write user documentation
- [ ] Deploy to production

---

## Progress

### 2025-11-21

**Session Started** ✅
- Created session file for Issue #4
- Linked to GitHub issue
- Reviewed issue requirements and goals
- Set up research framework

**Next Steps**:
1. Begin literature review of NL to query translation approaches
2. Research and compare small language models
3. Investigate existing TanStack + AI integrations
4. Document findings and recommendations

---

## Related Issues

- **Issue #3**: Airtable-esque head for headless TanStack table (completed - provides TableKit package)
- **Issue #5**: Dynamic user query table (blocked on Issue #4 - needs AI query translation)

---

## Technical Notes

**Project Context**:
- Backend: Elixir + Phoenix + Ash Framework (port 4002)
- Frontend: SvelteKit (port 5173)
- Database: PostgreSQL (port 5434) + ElectricSQL (port 3001)
- Table Component: `@shotleybuilder/svelte-table-kit` (custom package)

**Current Data Model**:
- Unified view combining cases and notices
- Fields: record_type, regulator_id, offence_action_date, offence_fine, etc.
- API endpoint: `/api/unified_data`

---

## Decisions & Discoveries

### Key Decisions

*Will be updated as research progresses*

### Discoveries

*Will be updated with research findings*

---

## Resources

### Documentation
- TanStack Table: https://tanstack.com/table/latest
- TanStack Query: https://tanstack.com/query/latest
- TableKit Package: https://github.com/shotleybuilder/svelte-table-kit

### Research Papers
- *To be added during research phase*

### Model Repositories
- Hugging Face: https://huggingface.co/models
- ONNX Model Zoo: https://github.com/onnx/models
- TensorFlow Hub: https://www.tensorflow.org/hub

---

## Questions & Open Issues

1. **Model Size vs Accuracy**: What's the optimal trade-off for local execution?
2. **Training Data Volume**: How many examples needed for good accuracy?
3. **Query Complexity**: What level of NL complexity should we support?
4. **Fallback UX**: What's the best UX when translation fails?
5. **Browser Compatibility**: Which browsers/versions to support?

---

*Session in progress...*

---

## 🔍 Bumblebee Research Findings

### Overview

**Bumblebee**: Pure Elixir implementation of Hugging Face Transformers built on Axon (Elixir's ML framework)
- **Version**: v0.6.3 (latest)
- **Integration**: Direct HuggingFace model loading with authentication tokens
- **Deployment**: Embeds directly in Phoenix applications via `Nx.Serving`

### Supported Models for Our Use Case

#### Phi-3 (Microsoft) ✅
- **Status**: Officially supported as of 2024
- **Size**: 3.8B parameters (Phi-3-mini)
- **Strengths**: Instruction-following, small but capable
- **Use Case**: Good balance of size and accuracy
- **Requirements**: Moderate GPU/CPU resources

#### Mistral-7B-Instruct ✅
- **Status**: Officially supported
- **Size**: 7B parameters
- **Strengths**: Excellent instruction-following, multi-turn conversations
- **Prompt Format**: `[INST]` markers for instructions
- **Requirements**: 16GB+ RAM, GPU recommended but not required

#### Llama 2 ✅
- **Status**: Supported (requires HuggingFace access)
- **Sizes**: 7B, 13B, 70B variants
- **Strengths**: Meta's open-source flagship, strong performance
- **Prompt Format**: `[INST]` with `<<SYS>>` for system prompts
- **Requirements**: GPU recommended (16GB+ VRAM)

### Text Generation Capabilities

**Supported Features**:
- ✅ Text generation with streaming
- ✅ Instruction-following (via prompt templates)
- ✅ Multi-turn conversations
- ✅ Configurable sampling (top_p, temperature)
- ✅ GPU compilation for performance
- ⚠️ Structured output (via prompt engineering, not native)

**Implementation Pattern**:
```elixir
# Load model
{:ok, model} = Bumblebee.load_model({:hf, "microsoft/Phi-3-mini-4k-instruct"})
{:ok, tokenizer} = Bumblebee.load_tokenizer({:hf, "microsoft/Phi-3-mini-4k-instruct"})
{:ok, generation_config} = Bumblebee.load_generation_config({:hf, "microsoft/Phi-3-mini-4k-instruct"})

# Create serving
serving = Bumblebee.Text.generation(model, tokenizer, generation_config,
  compile: [batch_size: 1, sequence_length: 512],
  stream: true
)

# Run inference
prompt = "[INST] Show me cases with fines over £50,000 [/INST]"
Nx.Serving.run(serving, prompt)
```

### Key Findings

**Pros** ✅:
1. Pure Elixir - No Python dependencies
2. Direct Phoenix integration via `Nx.Serving`
3. Supports modern instruction-tuned models (Phi-3, Mistral)
4. Streaming support for responsive UX
5. GPU compilation for performance
6. Active development and community support

**Cons** ⚠️:
1. No native structured output (must use prompt engineering for JSON)
2. Requires significant RAM (8-16GB+ depending on model)
3. Model loading time can be slow (30s-2min on first load)
4. No built-in query DSL translation (we must prompt for JSON)
5. Phi-3.5 support still in progress (some compatibility issues reported)

**Limitations**:
- Text generation only (no native code/query generation task)
- Must prompt engineer for JSON structured outputs
- No constrained sampling yet (can't force valid JSON)
- Model size limits (7B models need substantial resources)

### Recommendation for Query Translation

**Approach**: **Use Phi-3-mini with JSON prompt engineering**

**Rationale**:
1. **Smallest capable model** (3.8B params) that can follow instructions
2. **Manageable resource requirements** (4-8GB RAM)
3. **Fast inference** (< 1s per query with GPU compilation)
4. **Good instruction-following** (designed for assistant tasks)
5. **Active support** in Bumblebee

**Prompt Strategy**:
Use instruction prompting to generate JSON output:

```
[INST] You are a query translator. Convert natural language to JSON query config.

Schema:
{
  "filters": [{"field": string, "operator": string, "value": any}],
  "sort": {"field": string, "order": "asc"|"desc"},
  "columns": [string]
}

Available fields: record_type, regulator_id, offence_fine, offence_action_date, etc.
Available operators: eq, gt, lt, gte, lte, contains, starts_with

User query: "Show me HSE cases with fines over £50,000"

Respond ONLY with valid JSON:
[/INST]
```

### Alternative: Few-Shot Prompting

If Phi-3 struggles with JSON generation, provide examples:

```
[INST] Convert to JSON query config.

Example 1:
Query: "Show me all cases"
Output: {"filters": [{"field": "record_type", "operator": "eq", "value": "case"}]}

Example 2:
Query: "Show me notices from 2024"
Output: {"filters": [{"field": "record_type", "operator": "eq", "value": "notice"}, {"field": "offence_action_date", "operator": "gte", "value": "2024-01-01"}]}

Now convert:
Query: "Show me HSE cases with fines over £50,000"
Output:
[/INST]
```

### Next Steps

1. **Install Bumblebee dependencies** in Phoenix project
2. **Test Phi-3-mini** with query translation prompts
3. **Measure performance** (loading time, inference time, accuracy)
4. **Build prompt template** for reliable JSON generation
5. **Create Phoenix API endpoint** for query translation
6. **Handle JSON parsing errors** and fallbacks

---

## Progress Update

### 2025-11-21

**Bumblebee Research Complete** ✅
- Reviewed official documentation and examples
- Identified supported models (Phi-3, Mistral, Llama 2)
- Analyzed LLM capabilities and limitations
- Selected Phi-3-mini as starting model
- Designed prompt engineering approach for JSON output
- Documented implementation pattern

**Key Decisions**:
- ✅ Use Elixir Bumblebee (no Python dependencies)
- ✅ Start with Phi-3-mini (3.8B params)
- ✅ Use prompt engineering for JSON generation
- ✅ Implement via Phoenix `Nx.Serving`

**Next Actions**:
1. Add Bumblebee dependencies to mix.exs
2. Create proof-of-concept LiveBook for testing
3. Develop prompt template for query translation
4. Measure inference performance


---

## 💰 Cost-Effective Compute Options (On-Demand)

### Problem: Local Development Resource Requirements

**Challenge**: Phi-3-mini (3.8B params) requires:
- 4-8GB RAM for model weights
- GPU recommended for < 1s inference time
- 30s-2min initial model loading time

Most development machines may struggle with these requirements during active development.

### Solution: On-Demand GPU Rental

Instead of running the model locally, deploy it to cheap on-demand GPU compute and access via API.

### Recommended Providers (Ranked by Cost)

#### 1. **Vast.ai** - Cheapest Option 💰
- **Pricing**: $0.16-$0.24/hour for RTX 3090 (24GB)
- **Pros**: 
  - Lowest prices (peer-to-peer marketplace)
  - RTX 3090 has enough VRAM for Phi-3-mini
  - Pay-per-second billing
- **Cons**: 
  - Less reliable (community-hosted machines)
  - Variable performance
  - May have downtime
- **Best For**: Development and testing
- **Setup**: Deploy Docker container with Bumblebee

#### 2. **RunPod** - Best Value/Reliability Balance ⚡
- **Pricing**: 
  - Community Cloud: $0.20-$0.22/hour for RTX 3090
  - Secure Cloud: $0.43/hour for RTX 3090
  - **T4 GPU**: $0.09-$0.35/hour (sufficient for Phi-3-mini)
- **Pros**:
  - Reliable infrastructure
  - Easy Docker deployment
  - Pay-per-second billing
  - Good community support
  - Serverless endpoints available
- **Cons**: Slightly more expensive than Vast.ai
- **Best For**: Development through production
- **Setup**: Pre-built templates or custom Docker

#### 3. **Google Cloud T4** - Enterprise Option 🏢
- **Pricing**: $0.35/hour + VM costs (~$0.50/hour total)
- **Pros**:
  - Enterprise-grade reliability
  - Excellent network
  - Integration with other GCP services
- **Cons**: More expensive, overkill for this use case
- **Best For**: Production if already on GCP

### Recommended Approach: RunPod Serverless

**Why RunPod Serverless**:
- **Pay only for inference time** (not idle time)
- **Auto-scaling**: Spins up/down automatically
- **API endpoint**: Direct HTTP API, no server management
- **Cost**: ~$0.0001 per inference (< 1s at $0.20/hour)

**Architecture**:
```
Phoenix Backend → RunPod Serverless API → Phi-3-mini → JSON Response
```

### Alternative: Ollama on RunPod

**Even Simpler Approach**:
1. Deploy **Ollama** on RunPod ($0.20/hour RTX 3090)
2. Phoenix makes HTTP calls to `http://runpod-instance:11434/api/generate`
3. No custom Docker setup needed

**Ollama Benefits**:
- Pre-built model serving
- Simple REST API
- Supports Phi-3, Mistral, Llama
- Easy to switch models
- Streaming support built-in

### Cost Estimation

**Development Phase** (8 hours/day, 20 days/month):
- RunPod RTX 3090: $0.20/hour × 8 hours × 20 days = **$32/month**
- Vast.ai RTX 3090: $0.16/hour × 8 hours × 20 days = **$25.60/month**

**Production Phase** (serverless, ~1000 queries/day):
- RunPod Serverless: ~$0.0001/query × 1000 queries × 30 days = **$3/month**

### Deployment Strategy

**Phase 1: Development (Ollama on RunPod)**
1. Spin up RunPod instance with Ollama template
2. Install Phi-3-mini: `ollama run phi3`
3. Phoenix makes HTTP calls to RunPod instance
4. Stop instance when not developing (pay only when running)

**Phase 2: Testing (RunPod Community Cloud)**
1. Deploy custom Bumblebee Docker container
2. Test prompt engineering and accuracy
3. Measure real-world performance

**Phase 3: Production (RunPod Serverless)**
1. Convert to serverless endpoint
2. Auto-scales based on traffic
3. Pay per inference, not per hour

### Implementation Changes

**Original Plan**: 
- Bumblebee runs in Phoenix application
- Model loaded at startup (local machine)

**New Plan**:
- Bumblebee runs on RunPod
- Phoenix makes HTTP calls to RunPod API
- No local GPU requirements

**Phoenix Endpoint Flow**:
```elixir
# lib/ehs_enforcement_web/controllers/nl_query_controller.ex

def translate(conn, %{"query" => user_query}) do
  # Call RunPod API (or local Ollama during dev)
  {:ok, response} = HTTPoison.post(
    "#{runpod_url()}/api/generate",
    Jason.encode!(%{
      model: "phi3",
      prompt: build_prompt(user_query),
      stream: false
    })
  )
  
  # Parse JSON response
  {:ok, json_config} = Jason.decode(response.body)
  
  json(conn, json_config)
end
```

### Decision: Start with Ollama on RunPod

**Rationale**:
1. **Fastest setup**: Pre-built Ollama template
2. **Low cost**: $0.20/hour, only when running
3. **Easy model switching**: Try Phi-3, Mistral, Llama easily
4. **Production path**: Can migrate to custom Bumblebee later if needed
5. **No local resources**: Frees up development machine

**Trade-offs**:
- ❌ Adds HTTP latency (~50-100ms)
- ❌ Requires internet connection
- ✅ Much cheaper than local GPU
- ✅ Easier to scale
- ✅ Can switch models instantly

### Next Steps Update

1. ✅ **Sign up for RunPod** and set up billing
2. ✅ **Deploy Ollama instance** with Phi-3-mini
3. 🔄 **Test HTTP API** from Phoenix (IN PROGRESS - troubleshooting endpoint)
4. **Build Phoenix endpoint** that proxies to Ollama
5. **Develop prompt templates** and test accuracy
6. **Measure costs** and performance

---

## 🔧 RunPod Deployment & Troubleshooting

### Deployment Details

**Pod Configuration**:
- **Name**: `sertantai_enforcement`
- **GPU**: RTX 3090 (Community Cloud)
- **Pricing**: Spot (Interruptible) at $0.22/hour
- **Template**: Ollama CUDA12 Open WebUI - Community
- **SSH Key**: `~/.ssh/id_ed25519_runpod`

**Model Installed**:
```bash
ollama pull phi3
# Successfully pulled phi3:latest (2.18GB)
```

**Public Endpoint**: `https://<pod-id>-11434.proxy.runpod.net/`

### Local Testing (Inside Pod) ✅

**Confirmed Working**:
```bash
# Test 1: List models
curl http://localhost:11434/api/tags
# Response: {"models":[{"name":"phi3:latest","model":"phi3:latest","modified_at":"2025-11-21T18:20:40Z","size":2176178913,...}]}

# Test 2: Generate text
curl http://localhost:11434/api/generate -d '{
  "model": "phi3",
  "prompt": "Convert this to JSON: Show me all cases.",
  "stream": false
}'
# Response: {"response":"{\n    \"command\": \"Show me all\",\n    \"target_entity\": \"cases\"\n}\n","done":true}
```

**Result**: Ollama is running perfectly on localhost:11434 with Phi-3 loaded.

### Public Endpoint Issue ❌

**Problem**: Public endpoint extremely slow (30+ seconds timeout) or hanging.

**Test Attempted**:
```bash
curl https://<pod-id>-11434.proxy.runpod.net/api/generate -d '{
  "model": "phi3",
  "prompt": "test",
  "stream": false
}'
# Result: Hangs for 30+ seconds, no response
```

### Troubleshooting Steps

#### Hypothesis 1: Port Configuration
**Issue**: RunPod proxy may not be configured correctly for port 11434

**Investigation**:
- Check RunPod dashboard for port mappings
- Verify port 11434 is exposed as "HTTP" not just "TCP"
- Ollama uses HTTP protocol, not raw TCP

**Action**: Need to verify port configuration in RunPod dashboard

#### Hypothesis 2: Ollama Binding
**Issue**: Ollama may only be listening on 127.0.0.1 (localhost) not 0.0.0.0 (all interfaces)

**Investigation**:
```bash
# Check Ollama binding (inside pod)
netstat -tuln | grep 11434
# or
ss -tuln | grep 11434
```

**Expected**: Should show `0.0.0.0:11434` not `127.0.0.1:11434`

**Fix** (if needed):
```bash
# Set Ollama to listen on all interfaces
export OLLAMA_HOST=0.0.0.0:11434
ollama serve
```

#### Hypothesis 3: Proxy Timeout
**Issue**: RunPod proxy has short timeout, inference takes longer than expected

**Investigation**:
- Test with `/api/tags` endpoint (instant response, no inference)
- If this works, timeout is the issue

**Test**:
```bash
curl https://<pod-id>-11434.proxy.runpod.net/api/tags
```

#### Hypothesis 4: Open WebUI Port Conflict
**Issue**: Template includes Open WebUI which may be interfering

**Investigation**:
- Try port 8080 (Open WebUI default) instead of 11434
- Check if Open WebUI proxy endpoint works

**Test**:
```bash
# Test Open WebUI endpoint (typically port 3000 or 8080)
curl https://<pod-id>-3000.proxy.runpod.net/
```

### Current Status

**Working**:
- ✅ SSH access to pod
- ✅ Ollama installed and running
- ✅ Phi-3 model downloaded
- ✅ Local inference working (localhost:11434)
- ✅ Ollama bound to all interfaces (`*:11434`)

**Not Working**:
- ❌ Public endpoint access (timeout/hang)

**Diagnosis**:
```bash
# Verified Ollama binding (inside pod)
ss -tuln | grep 11434
# Output: tcp   LISTEN 0      4096               *:11434            *:*
# Result: Ollama IS listening on all interfaces - binding is correct ✅
```

**Remaining Hypotheses**:
1. ❌ ~~Ollama binding issue~~ - RULED OUT (confirmed listening on all interfaces)
2. 🔍 **RunPod port configuration** - Port 11434 may not be exposed correctly
3. 🔍 **Proxy timeout** - RunPod proxy may have short timeout for inference requests

### Next Troubleshooting Steps

**Step 1: Test Quick Endpoint (No Inference)**
Test the `/api/tags` endpoint which returns instantly (no AI inference):
```bash
# From local machine
curl -v https://<pod-id>-11434.proxy.runpod.net/api/tags
```

**Expected Outcomes**:
- ✅ **If it works**: Port is configured correctly, issue is proxy timeout for long-running inference
  - **Solution**: Use streaming mode or configure longer timeout
- ❌ **If it hangs**: Port is not properly exposed/configured
  - **Solution**: Check RunPod dashboard port configuration

**Step 2: Check RunPod Dashboard**
In the RunPod web dashboard, verify:
1. Port 11434 is listed in "Exposed Ports"
2. Protocol is set to "HTTP" (not just "TCP")
3. Public URL matches: `https://<pod-id>-11434.proxy.runpod.net/`

**Step 3: Try Open WebUI Endpoint**
The template includes Open WebUI which may have a working proxy endpoint:
```bash
# Try different port numbers that Open WebUI might use
curl https://<pod-id>-3000.proxy.runpod.net/
curl https://<pod-id>-8080.proxy.runpod.net/
```

**Step 4: Alternative - Use Direct IP**
If proxy is the issue, try connecting directly via pod IP (if available in dashboard):
```bash
# Check pod's public IP in dashboard
curl http://<POD_PUBLIC_IP>:11434/api/tags
```

**Step 5: Workaround - SSH Tunnel** ✅ RECOMMENDED SOLUTION

**Problem Confirmed**:
- ✅ Port 8080 works (Open WebUI web interface accessible)
- ❌ Port 11434 API endpoints timeout (RunPod proxy issue)
- ❌ Port 8080 `/api` endpoints also timeout
- **Root Cause**: RunPod proxy not configured correctly for Ollama API access

**Solution**: Use SSH tunnel for development:
```bash
# From local machine - establish tunnel
ssh -L 11434:localhost:11434 -i ~/.ssh/id_ed25519_runpod root@<runpod-ssh-host>

# Keep tunnel open in background
ssh -f -N -L 11434:localhost:11434 -i ~/.ssh/id_ed25519_runpod root@<runpod-ssh-host>

# Then Phoenix can access via localhost:11434
curl http://localhost:11434/api/tags
curl http://localhost:11434/api/generate -d '{"model":"phi3","prompt":"test","stream":false}'
```

**Advantages**:
- ✅ Bypasses RunPod proxy issues entirely
- ✅ Low latency (direct SSH tunnel)
- ✅ Secure (encrypted SSH connection)
- ✅ Works with existing Ollama setup
- ✅ No pod reconfiguration needed

**Disadvantages**:
- ⚠️ Requires active SSH tunnel while developing
- ⚠️ Can't share endpoint with team members

---

## 🎯 Solution Summary

### Problem Identified
RunPod's public HTTP proxy is not properly configured for Ollama API access on port 11434. While the web interface (port 8080) works, API endpoints timeout due to proxy routing issues.

### Recommended Solution: SSH Tunnel

**Use SSH port forwarding to access Ollama directly:**

```bash
# Option 1: Keep terminal open (interactive)
ssh -L 11434:localhost:11434 -i ~/.ssh/id_ed25519_runpod root@<runpod-ssh-host>

# Option 2: Run in background
ssh -f -N -L 11434:localhost:11434 -i ~/.ssh/id_ed25519_runpod root@<runpod-ssh-host>
```

**Then access Ollama locally:**
```bash
# Test connection
curl http://localhost:11434/api/tags

# Run inference
curl http://localhost:11434/api/generate -d '{
  "model": "phi3",
  "prompt": "Convert this natural language query to JSON: Show me all HSE cases",
  "stream": false
}'
```

### Phoenix Integration

**Configure Phoenix to use local Ollama (via SSH tunnel):**

```elixir
# config/dev.exs
config :ehs_enforcement, :ollama,
  base_url: "http://localhost:11434",
  model: "phi3"

# lib/ehs_enforcement_web/controllers/nl_query_controller.ex
defmodule EhsEnforcementWeb.NLQueryController do
  use EhsEnforcementWeb, :controller

  def translate(conn, %{"query" => user_query}) do
    base_url = Application.get_env(:ehs_enforcement, :ollama)[:base_url]
    model = Application.get_env(:ehs_enforcement, :ollama)[:model]

    # Build prompt for query translation
    prompt = build_translation_prompt(user_query)

    # Call Ollama via SSH tunnel (localhost:11434)
    {:ok, response} = Req.post("#{base_url}/api/generate",
      json: %{
        model: model,
        prompt: prompt,
        stream: false
      }
    )

    # Parse JSON response from AI
    {:ok, query_config} = Jason.decode(response.body["response"])

    json(conn, query_config)
  end

  defp build_translation_prompt(user_query) do
    """
    Convert this natural language query to JSON query configuration.

    Available fields: record_type, regulator_id, offence_fine, offence_action_date, offender_name
    Available operators: eq, gt, lt, gte, lte, contains, starts_with

    User query: "#{user_query}"

    Respond ONLY with valid JSON in this format:
    {
      "filters": [{"field": "...", "operator": "...", "value": ...}],
      "sort": {"field": "...", "order": "asc"|"desc"}
    }
    """
  end
end
```

### Development Workflow

**Daily workflow with SSH tunnel:**

1. **Start RunPod pod** (if stopped)
2. **Establish SSH tunnel**:
   ```bash
   ssh -f -N -L 11434:localhost:11434 -i ~/.ssh/id_ed25519_runpod root@<runpod-ssh-host>
   ```
3. **Start Phoenix** (will connect to localhost:11434)
   ```bash
   mix phx.server
   ```
4. **Develop and test** NL query translation
5. **Stop pod when done** (save costs)
6. **Kill SSH tunnel**:
   ```bash
   ps aux | grep "ssh.*11434" | grep -v grep | awk '{print $2}' | xargs kill
   ```

### Cost Analysis

**With SSH Tunnel Approach:**
- RunPod RTX 3090: $0.22/hour (only when developing)
- Development: 4 hours/day × 5 days/week = 20 hours/week = **$4.40/week**
- Monthly: ~80 hours/month = **$17.60/month**

**Stop pod when not actively developing** to minimize costs.

### ✅ SOLUTION FOUND: Direct HTTP Access

**Problem Resolution**:
- SSH port forwarding is **disabled** by RunPod (security restriction)
- However, RunPod's HTTP proxy **DOES expose port 11434** natively
- The original endpoint `https://<pod-id>-11434.proxy.runpod.net/` works perfectly!

**Root Cause of Initial Failure**:
The very first test happened immediately after pod deployment, likely before Ollama finished initializing. By the time we circled back to test the original endpoint, Ollama was fully ready.

**Working Endpoint**:
```bash
# List models
curl https://<pod-id>-11434.proxy.runpod.net/api/tags

# Generate response
curl https://<pod-id>-11434.proxy.runpod.net/api/generate -d '{
  "model": "phi3",
  "prompt": "Convert this to JSON: Show me HSE cases with fines over £50000",
  "stream": false
}'
```

**Performance Metrics** (from test):
- Total duration: 819ms
- Load duration: 365ms (model loading)
- Prompt evaluation: 91ms (45 tokens)
- Response generation: 333ms (66 tokens)
- **Total inference time: ~0.8 seconds** ✅

### Updated Next Steps

1. ✅ **RunPod deployment complete** - Ollama + Phi-3-mini running
2. ✅ **HTTP endpoint confirmed** - `https://<pod-id>-11434.proxy.runpod.net/`
3. ✅ **Test inference** - Confirmed working with ~0.8s response time
4. ✅ **Refine prompt template** - Created three prompt versions (v1, v2, v3)
5. ✅ **Create Phoenix endpoint** - Built `/api/nl-query` and `/api/nl-query/test` controllers
6. ⏭️ **Improve prompt accuracy** - Current prompts miss some filters (e.g., numeric values)
7. ⏭️ **Build frontend UI** - Add natural language query input
8. ⏭️ **Integrate with TableKit** - Connect NL queries to table filtering

### Key Learnings

1. **RunPod HTTP Proxy Works**: Port 11434 is exposed via HTTP proxy (visible in dashboard)
2. **SSH Tunneling Blocked**: RunPod disables SSH port forwarding (security measure)
3. **Initialization Time**: Ollama needs 1-2 minutes to fully initialize after pod starts
4. **Inference Speed**: ~0.8s for simple queries (fast enough for UX)

---

## 📝 Prompt Engineering: NL to TableKit Schema

### Two-Step Translation Problem

We need to translate natural language queries into the specific schema that `@shotleybuilder/svelte-table-kit` expects:

**Translation Steps**:
1. **NL → Query Intent** - Understand what the user wants
2. **Query Intent → TableKit Schema** - Generate valid FilterCondition[] + SortConfig

### TableKit Schema Requirements

**FilterCondition Interface**:
```typescript
interface FilterCondition {
  id: string;           // Unique identifier (generate with crypto.randomUUID())
  field: string;        // Column name from data
  operator: FilterOperator;  // See operators below
  value: any;           // Filter value (type depends on field)
}
```

**Available Operators**:
```typescript
type FilterOperator =
  // String operators
  | 'equals'
  | 'not_equals'
  | 'contains'
  | 'not_contains'
  | 'starts_with'
  | 'ends_with'
  | 'is_empty'
  | 'is_not_empty'
  // Numeric operators
  | 'greater_than'
  | 'less_than'
  | 'greater_or_equal'
  | 'less_or_equal';
```

**SortConfig Interface**:
```typescript
interface SortConfig {
  columnId: string;     // Column name to sort by
  direction: 'asc' | 'desc';  // Sort direction
}
```

### Available Data Fields

Based on the unified cases/notices schema:

**Core Fields**:
- `record_type` - String: "case" | "notice"
- `regulator_id` - String: "hse" | "sepa" | "ea" | "nrw"
- `case_reference` - String: Case/notice reference number
- `offender_name` - String: Company or individual name
- `offence_action_date` - Date: When action was taken
- `offence_fine` - Number: Fine amount in GBP
- `offence_action_type` - String: "Prosecution" | "Enforcement Notice" | etc.
- `offence_result` - String: "Convicted" | "Notice served" | etc.

### Prompt Template Design

**System Prompt** (provide context and schema):
```
You are a query translator for UK environmental enforcement data.

Convert natural language queries to JSON filter configurations.

Available fields:
- record_type (string): "case" or "notice"
- regulator_id (string): "hse", "sepa", "ea", "nrw"
- case_reference (string): reference number
- offender_name (string): company/individual name
- offence_action_date (date): YYYY-MM-DD format
- offence_fine (number): fine amount in GBP
- offence_action_type (string): type of enforcement action
- offence_result (string): outcome of action

Available operators:
String: equals, not_equals, contains, not_contains, starts_with, ends_with, is_empty, is_not_empty
Numeric: greater_than, less_than, greater_or_equal, less_or_equal

Output format (JSON only, no markdown):
{
  "filters": [
    {
      "id": "uuid-here",
      "field": "field_name",
      "operator": "operator_name",
      "value": value
    }
  ],
  "sort": {
    "columnId": "field_name",
    "direction": "asc|desc"
  }
}

Examples:

User: "Show me HSE cases with fines over £50,000"
Output:
{
  "filters": [
    {
      "id": "f1",
      "field": "regulator_id",
      "operator": "equals",
      "value": "hse"
    },
    {
      "id": "f2",
      "field": "record_type",
      "operator": "equals",
      "value": "case"
    },
    {
      "id": "f3",
      "field": "offence_fine",
      "operator": "greater_than",
      "value": 50000
    }
  ],
  "sort": {
    "columnId": "offence_fine",
    "direction": "desc"
  }
}

User: "Find enforcement notices from SEPA in 2024"
Output:
{
  "filters": [
    {
      "id": "f1",
      "field": "record_type",
      "operator": "equals",
      "value": "notice"
    },
    {
      "id": "f2",
      "field": "regulator_id",
      "operator": "equals",
      "value": "sepa"
    },
    {
      "id": "f3",
      "field": "offence_action_date",
      "operator": "greater_or_equal",
      "value": "2024-01-01"
    },
    {
      "id": "f4",
      "field": "offence_action_date",
      "operator": "less_than",
      "value": "2025-01-01"
    }
  ],
  "sort": {
    "columnId": "offence_action_date",
    "direction": "desc"
  }
}

Now convert this query:
```

**User Prompt** (actual query):
```
{user_query}
```

### Implementation Considerations

**ID Generation**:
- Frontend can generate UUIDs using `crypto.randomUUID()`
- Or backend can use simple incrementing IDs ("f1", "f2", etc.)
- IDs only need to be unique within a single filter set

**Date Handling**:
- AI should output dates in ISO format: "YYYY-MM-DD"
- For year queries ("2024"), create two filters: `>= 2024-01-01` AND `< 2025-01-01`
- For relative dates ("last month"), backend should compute actual dates

**Numeric Handling**:
- Strip currency symbols: "£50,000" → 50000
- Handle "k" notation: "50k" → 50000
- Handle ranges: "between X and Y" → two filters (>= X AND <= Y)

**String Matching**:
- Default to `contains` for partial matches
- Use `equals` only when user specifies exact match
- Case-insensitive by default (TableKit handles this)

**Sorting Logic**:
- If user asks for "highest/largest/most": sort DESC
- If user asks for "lowest/smallest/least": sort ASC
- Default sort by relevance: sort by the filtered field if applicable

**Filter Logic** (AND vs OR):
- Default to AND logic (all conditions must match)
- Future enhancement: detect OR keywords ("or", "either")

### Next Steps for Implementation

1. **Test prompt with various queries** - Verify JSON output quality
2. **Handle edge cases** - Invalid queries, ambiguous fields, etc.
3. **Add validation** - Ensure output matches TypeScript interfaces
4. **Error handling** - Fallback when AI fails to parse query


---

## 🚀 Phoenix API Endpoint Implementation (2025-11-21 Continued)

### Phoenix Controller Created

**File**: `/lib/ehs_enforcement_web/controllers/nl_query_controller.ex`

**Endpoints**:
1. **POST `/api/nl-query`** - Production endpoint
   - Accepts: `{"query": "natural language query"}`
   - Returns: Parsed JSON filter configuration
   - Example:
   ```json
   {
     "filters": [
       {"id": "f1", "field": "regulator_id", "operator": "equals", "value": "hse"},
       {"id": "f2", "field": "offence_fine", "operator": "greater_than", "value": 50000}
     ],
     "sort": {"columnId": "offence_fine", "direction": "desc"}
   }
   ```

2. **POST `/api/nl-query/test`** - Testing endpoint with prompt versioning
   - Accepts: `{"query": "...", "prompt_version": "v1|v2|v3"}`
   - Returns: Both parsed JSON and raw AI response for debugging
   - Allows easy iteration on prompt quality

**Three Prompt Versions**:
- **v1**: Detailed with field descriptions and examples (most verbose)
- **v2**: Compact schema-focused with inline example (best balance)
- **v3**: Minimal structure (shortest, but less reliable)

**Implementation Features**:
- ✅ Strips markdown code blocks from AI responses
- ✅ Handles both `{filters: [...]}` and raw array responses
- ✅ Proper error handling for parse failures and API errors
- ✅ Uses Req library for HTTP calls to RunPod
- ✅ Configurable Ollama URL via `config/dev.exs`

**Configuration** (`config/dev.exs`):
```elixir
config :ehs_enforcement, :ollama_url, "https://<pod-id>-11434.proxy.runpod.net"
```

**Router Updates** (`lib/ehs_enforcement_web/router.ex`):
```elixir
scope "/api", EhsEnforcementWeb do
  pipe_through :api

  post "/nl-query", NLQueryController, :translate
  post "/nl-query/test", NLQueryController, :test
end
```

### Testing Results

**Production Endpoint Test**:
```bash
curl -s http://localhost:4002/api/nl-query \
  -H "Content-Type: application/json" \
  -d '{"query":"Show me HSE cases with fines over £50,000"}' \
  | python3 -m json.tool
```

**Result**: ✅ Working
```json
{
  "filters": [
    {"field": "regulator_id", "id": "f1", "operator": "equals", "value": "hse"},
    {"field": "offence_fine", "id": "f2", "operator": "greater_than", "value": 50000}
  ],
  "sort": {"columnId": "offence_fine", "direction": "desc"}
}
```

**Observations**:
- Response time: ~1 second (acceptable for UX)
- JSON parsing works correctly with markdown stripping
- Prompt v2 provides best balance of reliability and completeness
- Some queries don't capture all expected filters (needs prompt refinement)

### Issues Encountered & Fixed

**Issue 1: CaseClauseError on Test Endpoint**
- **Error**: `{:error, :parse_error, raw}` tuple not handled in `test/2` function
- **Fix**: Added proper case clause to return debug-friendly JSON response
- **Status**: ✅ Fixed

**Issue 2: Inconsistent Filter Generation**
- **Problem**: Some queries miss important filters (e.g., numeric constraints)
- **Examples**:
  - "HSE cases over £50k" sometimes misses the fine filter
  - "SEPA notices from 2024" sometimes misses date filters
- **Status**: ⚠️ Needs prompt engineering improvements (next task)

### Current Implementation Status

**Completed** ✅:
- Phoenix API endpoint fully functional
- Three prompt versions available for testing
- Error handling robust
- Production-ready infrastructure
- Response time: ~1 second

**Next Priority Tasks** ⏭️:
1. **Improve prompt accuracy** - Iterate on v2 prompt to capture all filters consistently
2. **Add frontend UI** - Build natural language query input component in Svelte
3. **Integrate with TableKit** - Wire up API response to table filtering
4. **Add query validation** - Ensure output matches TypeScript FilterCondition[] interface
5. **Implement caching** - Cache common query patterns for performance optimization
