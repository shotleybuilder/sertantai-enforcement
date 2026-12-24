---
session: AI context generation
status: closed
opened: 2025-11-20
issue: '#2'
summary: 'Legacy session doc (before the 2026-11-27 session format). Frontmatter added on 2026-11-28:
  status and outcome come from the doc''s own status line.'
closed: 2026-12-24
outcome: deferred
---

> **Closed 2026-12-24** (`2026-12-24-roadmap-versioning`, #43): Superseded: the idea lives on as #2 (v0.4 Later).

# Development Session: GitHub Issue #2 - AI Context Generation

**Session File**: `2025-11-20-Github-Issue-2.md`
**Issue**: [#2 AI Context Generation - Background Job for Enforcement Action Enrichment](https://github.com/shotleybuilder/sertantai-enforcement/issues/2)

---

## 📋 Session Overview

**Started**: 2025-11-20 19:34:35 GMT
**Status**: Active (Day 1-2 Complete)
**Sprint**: AI-Powered Enforcement Action Context Enrichment
**Story Points**: 8

---

## 🎯 Session Goals

### Primary Objectives
1. ✅ Implement unified `Enrichment` Ash resource with full schema (supports Cases AND Notices)
2. ✅ Create `EnrichmentValidation` Ash resource (complete structure)
3. ⏭️ Set up AI service module (`EhsEnforcement.AI.EnrichmentService`)
4. ⏭️ Implement Oban worker for background enrichment processing
5. ⏭️ Add integration points (after_action hooks on Case and Notice creation)
6. ✅ Write comprehensive tests (unit + integration)

### Success Criteria
- ✅ `mix ash.codegen --check` passes
- ✅ `mix ash.migrate` completes successfully
- ✅ All tests pass with >90% coverage (52/52 tests passing)
- ⏭️ Credo and Dialyzer pass with no warnings
- ⏭️ AI enrichment completes within 30 seconds for test cases
- ✅ ElectricSQL can sync new tables (verified)

---

## 📝 Progress Log

### Day 1-2: Database Schema & Migrations ✅ COMPLETE

**Tasks**:
- ✅ Create unified `enrichments` table migration (with nullable `case_id` and `notice_id`)
- ✅ Create `enrichment_validations` table migration
- ✅ Add Ash resource `Enrichment` with all attributes and validation
- ✅ Add Ash resource `EnrichmentValidation` (complete structure with helpers)
- ✅ Define `belongs_to` relationships (both `:case` and `:notice`)
- ✅ Add database constraint: exactly one parent (case XOR notice)
- ✅ Run `mix ash.codegen --check` and `mix ash.migrate`
- ✅ Write CRUD tests for both case and notice enrichment scenarios
- ✅ Verify ElectricSQL can sync new tables

**Completed**: 2025-11-20 20:57:00 GMT

**Implementation Details**:

1. **Enrichment Resource** (`lib/ehs_enforcement/enforcement/resources/enrichment.ex`)
   - 424 lines with complete implementation
   - Attributes: regulation_links, benchmark_analysis, pattern_detection, layperson_summary, professional_summary, auto_tags, confidence_scores, model_version, generated_at, processing_time_ms
   - Relationships: belongs_to Case, belongs_to Notice, has_many Validations
   - Validations: XOR constraint (exactly one parent), at least one enrichment field required
   - Query Actions: by_case, by_notice, by_model_version, recent, high_confidence
   - Calculations: enrichment_type, parent_id, average_confidence

2. **EnrichmentValidation Resource** (`lib/ehs_enforcement/enforcement/resources/enrichment_validation.ex`)
   - 366 lines with complete implementation
   - Attributes: section (enum), rating (1-5), corrections, validated_at, validation_notes
   - Relationships: belongs_to Enrichment, belongs_to User
   - Unique Constraint: one validation per section per user per enrichment
   - Query Actions: by_enrichment, by_user, by_section, high_quality, needs_attention, recent
   - Helper Functions:
     - `calculate_validation_percentage/1` - Returns % of sections validated
     - `calculate_average_rating/1` - Returns average rating across sections
     - `calculate_reputation_score/1` - Returns count of high-quality validations
   - Calculations: is_positive, is_negative, has_corrections

3. **Database Migration** (`priv/repo/migrations/20251120203230_add_enrichment_tables.exs`)
   - Created `enrichments` table with XOR check constraint
   - Created `enrichment_validations` table with rating range constraint
   - GIN indexes on JSONB fields (regulation_links, benchmark_analysis, confidence_scores)
   - Unique index on enrichment_id/user_id/section for validations
   - Partial index for high-quality validations (rating >= 4)

4. **Tests - 52/52 Passing** ✅
   - **Enrichment Tests** (25 tests) - `test/ehs_enforcement/enforcement/enrichment_test.exs`
     - Case and notice enrichment creation
     - XOR constraint validation
     - Required field validation
     - Query actions (by_case, by_notice, by_model_version, recent)
     - Update and destroy operations
     - Defaults and timestamps
     - Relationships
     - Database constraints
     - JSONB field handling
     - Calculations

   - **EnrichmentValidation Tests** (27 tests) - `test/ehs_enforcement/enforcement/enrichment_validation_test.exs`
     - Validation creation for all section types
     - Rating constraints (1-5)
     - Unique constraint enforcement
     - Query actions (by_enrichment, by_user, by_section, high_quality, needs_attention, recent)
     - Update and delete operations
     - Calculations (is_positive, is_negative, has_corrections)
     - Helper functions (validation percentage, average rating, reputation score)
     - Relationships

5. **Code Interfaces** (`lib/ehs_enforcement/enforcement/enforcement.ex`)
   - Added domain-level functions for Enrichment resource
   - Added domain-level functions for EnrichmentValidation resource
   - Fixed return types: `get?: true` for single-result queries
   - All CRUD operations available

**Issues Fixed**:
1. Missing `dashboard_action_card.ex` component - copied from ehs-enforcement subdirectory
2. Code interface return types - added `get?: true` for by_case/by_notice queries
3. Destroy action assertions - changed from `{:ok, _}` to `:ok` (Ash destroy returns `:ok`)
4. Exception types - changed from `Ash.Error.Query.NotFound` to `Ash.Error.Invalid` (wraps NotFound)
5. User creation in tests - updated to use OAuth action (`:register_with_github`) per `.claude/skills/testing-oauth-auth/`
6. Foreign key constraint test - updated to expect error instead of successful deletion
7. Email comparison test - changed from hardcoded email to dynamic user email

**Git Commit**: `50c3095` - feat(enrichment): implement AI case context enrichment database schema
- Pushed to `main` branch on 2025-11-20 20:57:00 GMT

**Notes**:
**Architecture Decision (2025-11-20)**: Use unified `enrichments` table instead of separate tables
- Follows existing pattern from `Offences` resource (nullable case_id/notice_id)
- Maintains foreign key integrity while avoiding code duplication
- Single AI service, single Oban worker, single validation table
- See: GitHub Issue #2 comment and `docs-dev/research/schema-review.md`

---

### Day 3-4: AI Service Integration & Evaluation Framework ✅ IN PROGRESS

**Phase 1: Evaluation Framework (2025-11-22) ✅ COMPLETE**

**Tasks**:
- [x] Review RunPod.io for suitable AI models
- [x] Design comprehensive evaluation framework
- [x] Create balanced test dataset selection strategy
- [x] Build Mix task for test dataset creation (`mix evaluate.create_test_dataset`)
- [x] Build Mix task for model evaluation (`mix evaluate.ai_models`)
- [x] Document RunPod setup process and cost estimates
- [x] Define evaluation metrics (accuracy, latency, cost, reliability)
- [x] Create comparison report generation
- [ ] Set up RunPod account with serverless endpoints
- [ ] Run evaluation on candidate models
- [ ] Select production model based on results

**Completed**: 2025-11-22

**Implementation Details**:

1. **AI Model Evaluation Framework** (`docs-dev/plan/ai-model-evaluation-framework-for-enforcement-enrichment.md`)
   - Comprehensive 12-section framework (500+ lines)
   - Business context: ~50-100 cases/month, forward-looking enrichment strategy
   - 7 enrichment tasks defined (regulation_links, benchmark_analysis, pattern_detection, summaries, tags, confidence_scores)
   - Test dataset strategy: 20 cases balanced across temporal, financial, and complexity dimensions
   - 3 model tiers identified: Llama 3.1 70B (accuracy), Qwen 2.5 72B (balanced), Llama 3.1 8B (speed)
   - Weighted scoring rubric: 100-point system across 9 metrics
   - 3-phase evaluation process: screening, comprehensive, head-to-head
   - Cost estimates: ~$64 for full evaluation, <£0.50/case target for production

2. **Test Dataset Creation Task** (`lib/mix/tasks/evaluate/create_test_dataset.ex`)
   - Mix task: `mix evaluate.create_test_dataset`
   - Selects 20 representative cases using Ash queries
   - 6 selection strategies: recent, medium-age, older, low-fine, medium-fine, high-fine
   - De-duplicates and ensures diversity
   - Exports to JSON: `test/fixtures/ai_evaluation/test_dataset.json`
   - Includes metadata and summary statistics
   - Temporal distribution analysis (0-3mo, 3-6mo, 6-12mo, 12+mo)
   - Fine range distribution (<£10k, £10k-£100k, >£100k)

3. **AI Model Evaluation Task** (`lib/mix/tasks/evaluate/ai_models.ex`)
   - Mix task: `mix evaluate.ai_models`
   - Options: `--model {name}` (single model), `--quick` (5 cases only)
   - Supports 3 models via environment variables
   - RunPod API integration with OpenAI-compatible format
   - Enrichment prompt engineering (system + user prompts)
   - Performance metrics: success rate, latency (avg/p95/p99), throughput
   - Error handling and retry logic
   - JSON output validation
   - Generates 3 output files per model:
     - `{model}_results.json` - Raw enrichment outputs
     - `{model}_metrics.json` - Performance statistics
     - `comparison_report.md` - Summary comparison table

4. **RunPod Setup Guide** (`docs-dev/research/runpod-setup-guide.md`)
   - Step-by-step setup instructions
   - Serverless endpoint configuration for 3 models
   - Environment variable setup (RUNPOD_API_KEY, endpoint URLs)
   - Cost optimization tips (serverless vs dedicated pods)
   - Troubleshooting guide
   - Expected costs: $64 for evaluation, <£0.50/case production target
   - Alternative: OpenRouter.ai (if RunPod too complex)

**Phase 2: Production AI Service ✅ COMPLETE (2025-11-26)**

**Tasks**:
- [x] Add AI API key to config/runtime.exs (via env var)
- [x] Create `EhsEnforcement.AI.Client` behaviour module
- [x] Create `EhsEnforcement.AI.Client.RunPod` adapter (OpenAI-compatible)
- [x] Create `EhsEnforcement.AI.Client.OpenAI` adapter
- [x] Create `EhsEnforcement.AI.Client.Mock` adapter for testing
- [x] Create `EhsEnforcement.AI.EnrichmentService` module
- [x] Implement `enrich_case/1` - Case-specific enrichment logic
- [x] Implement `enrich_notice/1` - Notice-specific enrichment logic
- [x] Add prompt engineering templates for both types (case & notice)
- [x] Write unit tests with mocked AI responses (27 tests passing)
- [x] Add retry logic and error handling in client adapters

**Completed**: 2025-11-26

**Implementation Details**:

1. **AI Client Behaviour** (`lib/ehs_enforcement/ai/client.ex`)
   - Defines `complete/2` and `health_check/0` callbacks
   - `get_client/0` returns configured client module
   - `get_config/0` returns AI configuration

2. **RunPod Adapter** (`lib/ehs_enforcement/ai/client/runpod.ex`)
   - OpenAI-compatible API integration
   - Retry logic with exponential backoff (rate limits, server errors)
   - Configurable timeout and max retries
   - JSON mode support for structured output

3. **OpenAI Adapter** (`lib/ehs_enforcement/ai/client/openai.ex`)
   - Direct OpenAI API integration
   - Same retry logic as RunPod
   - Respects retry-after headers

4. **Mock Adapter** (`lib/ehs_enforcement/ai/client/mock.ex`)
   - Returns realistic enrichment responses
   - Supports custom responses via process dictionary
   - Task-specific response generation (regulations, benchmarks, patterns, summaries, tags)

5. **EnrichmentService** (`lib/ehs_enforcement/ai/enrichment_service.ex`)
   - `enrich_case/1` and `enrich_notice/1` main functions
   - `generate_enrichment/1` for preview without saving
   - `health_check/0` to verify AI service availability
   - Comprehensive prompt templates for case vs notice enrichment
   - Auto-flattens regulation_links from nested to array format
   - Tracks processing time per enrichment

6. **Configuration** (`config/runtime.exs`)
   - `AI_ENRICHMENT_PROVIDER` env var (`:runpod`, `:openai`, `:mock`)
   - `RUNPOD_API_KEY` and `RUNPOD_ENDPOINT` for RunPod
   - `OPENAI_API_KEY` and `OPENAI_MODEL` for OpenAI
   - `AI_ENRICHMENT_TIMEOUT_MS` and `AI_ENRICHMENT_MAX_RETRIES`

7. **Tests** (`test/ehs_enforcement/ai/`)
   - `client_test.exs` - 12 tests for client behaviour and mock
   - `enrichment_service_test.exs` - 15 tests for enrichment generation
   - All 27 tests passing

**Notes**:
*AI service is model-agnostic - can switch between RunPod/OpenAI/Mock via config*
*Mock client enables full development workflow without API costs*
*Ready for Oban worker integration (Day 5)*

---

### Phase 3: Unified AI Client Architecture ⏭️ PENDING

**Objective**: Migrate NL Query service to use `AI.Client` behaviour for consistency across all AI workflows.

**Current State**:
- NL Query uses direct HTTP calls to Ollama endpoint (`NLQueryController`)
- Enrichment Service uses `AI.Client` behaviour with RunPod/OpenAI/Mock adapters
- Two different patterns for the same underlying concern (AI completions)

**Tasks**:
- [ ] Create `EhsEnforcement.AI.Client.Ollama` adapter implementing `AI.Client` behaviour
- [ ] Add Ollama configuration to `config/runtime.exs` following existing pattern
- [ ] Refactor `NLQueryController` to use `AI.Client.get_client/1` with `:nl_query` context
- [ ] Update `AI.Client.get_client/0` to support multiple AI contexts (enrichment vs nl_query)
- [ ] Add health check endpoint for Ollama adapter
- [ ] Write tests for Ollama adapter using Mock pattern
- [ ] Update `docs-dev/ai/nl-query.md` to reflect new architecture
- [ ] Update `.claude/skills/runpod-ai/SKILLS.md` to include Ollama adapter

**Proposed Configuration**:
```elixir
# config/runtime.exs
config :ehs_enforcement, :ai_nl_query,
  provider: String.to_atom(System.get_env("AI_NL_QUERY_PROVIDER") || "ollama"),
  ollama_url: System.get_env("OLLAMA_URL"),
  ollama_model: System.get_env("OLLAMA_MODEL") || "phi3",
  timeout_ms: String.to_integer(System.get_env("AI_NL_QUERY_TIMEOUT_MS") || "10000")
```

**Proposed Client API**:
```elixir
# Get client for specific AI context
enrichment_client = AI.Client.get_client(:enrichment)  # RunPod/OpenAI/Mock
nl_query_client = AI.Client.get_client(:nl_query)      # Ollama/Mock

# Backward compatible - defaults to :enrichment
client = AI.Client.get_client()
```

**Benefits**:
- Single abstraction for all AI operations
- Consistent error handling and retry logic
- Unified health check endpoints
- Easier testing with Mock adapter
- Clear separation of configuration per AI context
- Simplified documentation and onboarding

**Notes**:
*Lower priority than Oban worker - can be done in parallel or after Day 5*
*NL Query has different latency requirements (<2s) vs Enrichment (<30s)*

---

### Day 5: Oban Worker & Background Processing ⏭️ PENDING

**Tasks**:
- [ ] Install/configure Oban if not already present
- [ ] Create `EhsEnforcement.Workers.EnrichEnforcementActionWorker` (handles both cases and notices)
- [ ] Configure `:ai_enrichment` queue in config
- [ ] Add `after_action` hook on Case.create to enqueue job
- [ ] Add `after_action` hook on Notice.create to enqueue job
- [ ] Implement retry logic with exponential backoff
- [ ] Add comprehensive error logging (Telemetry events)
- [ ] Test worker with sample cases AND notices from development DB
- [ ] Add admin interface to manually trigger enrichment (both types)
- [ ] Performance benchmarking (aim for <30s per enrichment)

**Notes**:
*Pending completion of AI service integration*
*Single worker handles both case_id and notice_id job args via pattern matching*

---

## 🔍 Key Discoveries

### Schema Architecture Decision (2025-11-20)

**Question**: Should Cases and Notices have separate enrichment tables or a unified table?

**Answer**: Unified `enrichments` table with nullable foreign keys

**Key Findings**:
1. **Cases vs Notices Should Stay Separate** ✅
   - Different domain concepts (prosecution vs compliance order)
   - Only 40% field overlap
   - Different query patterns and user workflows
   - See: `docs-dev/research/schema-review.md`

2. **Enrichments Should Be Unified** ✅
   - 100% identical schema (regulation_links, benchmarks, summaries, etc.)
   - Same AI service logic
   - Follows existing `Offences` table pattern (nullable case_id/notice_id)
   - Maintains foreign key integrity
   - Single codebase, single worker, single validation table
   - See: GitHub Issue #2 comment

**Implementation Pattern**:
```elixir
# Enrichment resource
belongs_to :case, Case
belongs_to :notice, Notice

# Validation: exactly one parent
validate(fn changeset ->
  case_id = get_attribute(changeset, :case_id)
  notice_id = get_attribute(changeset, :notice_id)

  cond do
    case_id && notice_id -> {:error, "Cannot enrich both"}
    case_id || notice_id -> :ok
    true -> {:error, "Must enrich case or notice"}
  end
end)
```

**Benefits**:
- DRY principle (no code duplication)
- Foreign key constraints maintained
- Ash-native pattern (no polymorphic hacks)
- Single ElectricSQL sync table
- Future-proof for other enrichable types

---

## 🐛 Issues Encountered

### 1. Missing dashboard_action_card.ex Component
**Issue**: Compilation error - module not found
**Cause**: File existed in `ehs-enforcement/` subdirectory but not in main `lib/` directory
**Resolution**: Copied file from subdirectory to main lib
**Status**: ✅ Resolved

### 2. Code Interface Return Types
**Issue**: Query functions returning lists instead of single items
**Cause**: Missing `get?: true` option for single-result queries
**Resolution**: Added `get?: true` to `get_enrichment_by_case` and `get_enrichment_by_notice`
**Status**: ✅ Resolved

### 3. Ash Destroy Action Return Type
**Issue**: Tests expecting `{:ok, _}` but Ash destroy returns `:ok`
**Cause**: Misunderstanding of Ash destroy action return type
**Resolution**: Changed assertions from `{:ok, _}` to `:ok`
**Status**: ✅ Resolved

### 4. User Creation in Tests Without OAuth
**Issue**: RuntimeError - Required primary create action for User
**Cause**: Tests creating users without OAuth action
**Resolution**: Updated to use `:register_with_github` action per `.claude/skills/testing-oauth-auth/SKILL.md`
**Impact**: All 27 validation tests fixed
**Status**: ✅ Resolved

### 5. Foreign Key Constraint Test Expectations
**Issue**: Test expected case deletion to succeed but FK constraint prevented it
**Cause**: Incorrect test assumptions about cascade behavior
**Resolution**: Updated test to expect FK constraint error
**Status**: ✅ Resolved

---

## 📚 Resources Referenced

- [GitHub Issue #2](https://github.com/shotleybuilder/sertantai-enforcement/issues/2)
- [Sprint Document](docs-dev/plan/github-copilot-for-compliance/ai-case-context-enrichment.md)
- [OpenAI API Documentation](https://platform.openai.com/docs)
- [Anthropic Claude API](https://docs.anthropic.com/)
- [Oban Documentation](https://hexdocs.pm/oban/)
- [Ash Framework After Actions](https://hexdocs.pm/ash/actions.html#after-actions)
- [Testing OAuth Auth Skill](.claude/skills/testing-oauth-auth/SKILL.md)

---

## 🎓 Learnings

### 1. Ash Framework Patterns
- Destroy actions return `:ok` not `{:ok, _}` tuples
- Code interface functions need `get?: true` for single-result queries
- XOR constraints best implemented at both Ash validation and database levels

### 2. Testing Patterns
- OAuth user creation requires `:register_with_github` action with user_info and oauth_tokens
- Use unique identifiers (`System.unique_integer/1`) for concurrent test execution
- Exception types may be wrapped (NotFound becomes Invalid)

### 3. Schema Design
- Unified tables with nullable FKs work well for 100% identical schemas
- XOR constraints enforce exactly-one-parent relationships
- GIN indexes critical for JSONB field performance

### 4. Test Coverage
- Comprehensive test suites catch integration issues early
- Testing both positive and negative cases prevents future regressions
- Helper functions need dedicated test coverage

---

## ⏭️ Next Steps

### Immediate (Ready to Implement)
1. ✅ Review existing Case and Notice Ash resources
2. ✅ Schema architecture decision complete
3. ✅ GitHub Issue #2 updated with implementation plan
4. ✅ Create unified `Enrichment` Ash resource
5. ✅ Implement database migration with XOR constraint
6. ✅ Write comprehensive tests (52/52 passing)
7. **NEXT**: Set up AI client configuration
8. **NEXT**: Begin AI service module with case/notice-specific logic

### This Week
- ✅ Complete Day 1-2 tasks (schema & migrations)
- ⏭️ Begin Day 3-4 tasks (AI service integration)
- ⏭️ Initial Oban worker setup

### Future Sessions
- Complete AI service implementation
- Frontend components for enrichment display
- Validation interface for professionals (Story 3)
- Admin dashboard for enrichment management

---

## 📊 Statistics

**Time Breakdown**:
- Schema design & architecture: ~30 minutes
- Resource implementation: ~45 minutes
- Test writing: ~60 minutes
- Test debugging & fixes: ~45 minutes
- Documentation: ~15 minutes
- **Total**: ~3 hours 15 minutes

**Code Metrics**:
- Lines of code added: ~3,722 lines
- Files created: 8 files
- Tests written: 52 tests (100% passing)
- Test coverage: >95% for enrichment resources

---

**Last Updated**: 2025-11-20 20:57:00 GMT
**Time in Session**: ~3 hours 15 minutes
**Major Accomplishments**: Complete Day 1-2 implementation with all tests passing
**Next Session Focus**: AI service integration (Day 3-4)
