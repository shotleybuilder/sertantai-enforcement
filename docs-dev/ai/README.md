# AI Services Architecture

> **The AI processing annex** (`docs/ai-processing.md`, #68, 2026-12-29) lists all five AI features: enrichment, plus the CAA, MCA, NRW and ORR parsers. All are off in prod. None goes on until its annex section is complete, its provider is in stack's `subprocessors.md`, and Jason has signed it off (the fleet policy, `sertantai-hub/devkit/ai/`).

> **NL Query was retired on 2026-11-30** (admin split step 7, #15). Enrichment is the only live AI service. The NL Query parts of this page are kept for history.

This directory documents the AI services and workflows used in the EHS Enforcement application.

## Overview

The application uses AI for two primary purposes:

| Service | Purpose | Provider | Location |
|---------|---------|----------|----------|
| [NL Query](./nl-query.md) (**retired 2026-11-30**) | Natural language → TableKit filters | Ollama (Phi3) on RunPod | deleted in split step 7 |
| [Enrichment](./enrichment.md) | Case/Notice contextual enrichment | RunPod/OpenAI (configurable) | `ai/enrichment_service.ex` |

## Architecture Diagram

```
┌─────────────────────────────────────────────────────────────────┐
│                        Frontend (Svelte)                        │
├─────────────────────────────────────────────────────────────────┤
│  Data Page                    │  Case/Notice Detail Pages       │
│  ┌─────────────────────┐      │  ┌─────────────────────┐        │
│  │ Natural Language    │      │  │ Enrichment Display  │        │
│  │ Query Input         │      │  │ (summaries, tags)   │        │
│  └──────────┬──────────┘      │  └──────────┬──────────┘        │
└─────────────┼─────────────────┼─────────────┼───────────────────┘
              │                               │
              ▼                               ▼
┌─────────────────────────────────────────────────────────────────┐
│                      Phoenix Backend                            │
├─────────────────────────────────────────────────────────────────┤
│                                                                 │
│  POST /api/nl-query              GET /api/enrichments/:id       │
│  ┌─────────────────────┐         ┌─────────────────────┐        │
│  │ NLQueryController   │         │ Enrichment Resource │        │
│  └──────────┬──────────┘         └──────────┬──────────┘        │
│             │                               │                   │
│             ▼                               ▼                   │
│  ┌─────────────────────┐         ┌─────────────────────┐        │
│  │ Ollama Client       │         │ EnrichmentService   │        │
│  │ (direct HTTP)       │         │ (AI.Client behaviour)│       │
│  └──────────┬──────────┘         └──────────┬──────────┘        │
│             │                               │                   │
└─────────────┼───────────────────────────────┼───────────────────┘
              │                               │
              ▼                               ▼
┌─────────────────────────┐     ┌─────────────────────────────────┐
│  RunPod: Ollama/Phi3    │     │  AI Provider (configurable)     │
│  (NL Query Translation) │     │  ├─ RunPod (OpenAI-compatible)  │
│                         │     │  ├─ OpenAI (GPT-4)              │
└─────────────────────────┘     │  └─ Mock (testing)              │
                                └─────────────────────────────────┘
```

## Configuration

### Environment Variables

```bash
# NL Query Service (Ollama)
OLLAMA_URL=https://your-runpod-endpoint.proxy.runpod.net

# Enrichment Service
AI_ENRICHMENT_PROVIDER=runpod    # or: openai, ollama, mock, none; unset or blank is none
RUNPOD_API_KEY=your-api-key
RUNPOD_ENDPOINT=https://api.runpod.ai/v2/your-endpoint/openai/v1
OPENAI_API_KEY=sk-...            # if using OpenAI provider
OPENAI_MODEL=gpt-4-turbo         # default model for OpenAI
AI_ENRICHMENT_TIMEOUT_MS=60000   # request timeout
AI_ENRICHMENT_MAX_RETRIES=3      # retry attempts
```

### AI off (prod's default since 0.3.2)

An unset, blank or `none` `AI_ENRICHMENT_PROVIDER` means AI is off (stack's compose passes it blank when no provider is set). `AI.Client.get_client/0` then returns `AI.Client.Disabled`, whose `complete/2` returns `{:error, :ai_disabled}`, so each caller takes its own error path instead of raising; `AI.Client.enabled?/0` says which. With AI off:
- NRW parses its news articles with the regex parser (`NrwArticleParser`), not the AI one;
- the CAA, MCA and ORR AI PDF parsers and enrichment return their errors.

Any other unknown value raises at the first AI call, naming the setting. The provider is read as a string (`AI.Client.provider_module/1`), never with `String.to_atom/1`.

### Development Defaults

In development, the enrichment service defaults to `:mock` provider, which returns realistic responses without API calls. The NL Query service requires a running Ollama endpoint.

## Service Comparison

| Aspect | NL Query | Enrichment |
|--------|----------|------------|
| **Trigger** | User input (real-time) | Background job (async) |
| **Latency requirement** | < 2s (interactive) | < 30s (batch acceptable) |
| **Model size** | Small (Phi3 ~3.8B) | Large (70B+ preferred) |
| **Output format** | JSON (TableKit config) | JSON (structured enrichment) |
| **Accuracy priority** | Medium (user can retry) | High (persisted data) |
| **Cost sensitivity** | High (frequent calls) | Low (< 100/month) |

## Future Considerations

1. **Unified Client Architecture** - Consider migrating NL Query to use `AI.Client` behaviour for consistency
2. **Model Evaluation** - Use `mix evaluate.ai_models` to benchmark different models
3. **Cost Monitoring** - Track token usage across both services
4. **Fallback Strategies** - Define degradation paths when AI services are unavailable

## Related Documentation

- [NL Query Service](./nl-query.md) - Detailed documentation for natural language query translation
- [Enrichment Service](./enrichment.md) - Detailed documentation for case/notice enrichment
- [Model Evaluation](./model-evaluation.md) - Framework for evaluating AI models
- [Research: AI in the client via MCP](./research-mcp-client-pattern.md) - Proposal (2026-11-27) to serve deterministic tools to users' own AI clients and retire in-app NL Query
- [Prompt Engineering](./prompts.md) - System prompts and prompt design principles

## RunPod Setup Guides

Detailed setup guides for deploying AI models on RunPod community pods:

| Model | Guide | Use Case | Min GPU |
|-------|-------|----------|---------|
| [Llama 3.1 8B](./runpod-llama-8b.md) | Speed baseline | Fast inference, cost-effective | 1x RTX 4090 |
| [Llama 3.1 70B](./runpod-llama-70b.md) | Accuracy baseline | Complex reasoning, legal analysis | 2x RTX 4090 (AWQ) |
| [Qwen 2.5 72B](./runpod-qwen-72b.md) | Balanced option | Strong structured output, open license | 2x RTX 4090 (AWQ) |

### Quick Start

1. Choose a model based on your needs (start with 8B for testing)
2. Follow the setup guide to deploy a RunPod community pod
3. Set environment variables with your endpoint URL
4. Run `mix evaluate.ai_models --model <model-name>` to test
