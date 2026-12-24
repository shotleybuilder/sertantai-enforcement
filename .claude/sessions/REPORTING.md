---
session: Reporting and analytics system (Phase 6 plan)
status: closed
opened: 2025-11-19
summary: 'Legacy session doc (before the 2026-11-27 session format). Frontmatter added on 2026-11-28:
  status and outcome come from the doc''s own status line.'
closed: 2026-12-24
outcome: deferred
---

> **Closed 2026-12-24** (`2026-12-24-roadmap-versioning`, #43): Superseded: the reporting ideas live on as #6 and #49 (v0.4).

# Reporting & Analytics System: Phase 6 Implementation Plan

**Date**: 2025-11-19
**Context**: Public routes migration Phase 6
**Stack**: PostgreSQL → Phoenix/Ash → ElectricSQL → TanStack DB → Svelte 5
**Status**: Planning

---

## 🎯 Executive Summary

This document defines the reporting and analytics implementation for the EHS Enforcement platform, covering both **charting technology recommendations** (the "how") and **report specifications** (the "what").

**Key Decision**: Use **Apache ECharts** for sophisticated charts + **TanStack Table** for data grids, leveraging local-first architecture for instant, interactive analytics without backend computation.

---

## 📊 Part 1: Technology Recommendations (The "How")

### Charting Libraries Evaluation

#### Option 1: Apache ECharts ⭐ **RECOMMENDED**

**Library**: `echarts-for-svelte` or `svelte-echarts`
**Website**: https://echarts.apache.org/

**Pros**:
- ✅ **Feature-rich**: Handles all chart types (bar, line, pie, scatter, heatmap, radar, tree, graph)
- ✅ **Performance**: Designed for large datasets (100k+ points)
- ✅ **Interactive**: Built-in zoom, pan, drill-down, brush select
- ✅ **TypeScript support**: Full type definitions
- ✅ **Svelte integration**: Multiple well-maintained wrappers
- ✅ **Mobile-friendly**: Touch gestures, responsive
- ✅ **Theming**: Professional themes out-of-box
- ✅ **Export**: SVG, PNG, PDF export built-in
- ✅ **No dependencies**: Self-contained, no D3.js bloat
- ✅ **Apache 2.0 license**: Free for commercial use

**Cons**:
- ⚠️ Learning curve for advanced features
- ⚠️ Bundle size: ~800KB (mitigated by code-splitting)

**Use Cases**:
- Time series analysis (cases/notices over time)
- Geographic heatmaps (enforcement by region)
- Multi-dimensional comparisons (agency performance)
- Complex drill-downs (sector → subsector → offender)

**Code Example**:
```svelte
<script lang="ts">
  import { Chart } from 'svelte-echarts'
  import { init, use } from 'echarts/core'
  import { LineChart } from 'echarts/charts'
  import { GridComponent, TooltipComponent } from 'echarts/components'
  import { CanvasRenderer } from 'echarts/renderers'

  // Tree-shake: only import what you need
  use([LineChart, GridComponent, TooltipComponent, CanvasRenderer])

  export let data: { date: string; count: number }[]

  $: option = {
    title: { text: 'Cases Over Time' },
    tooltip: { trigger: 'axis' },
    xAxis: { type: 'category', data: data.map(d => d.date) },
    yAxis: { type: 'value' },
    series: [{
      data: data.map(d => d.count),
      type: 'line',
      smooth: true
    }]
  }
</script>

<Chart {option} style="height: 400px;" />
```

---

#### Option 2: D3.js (Manual)

**Library**: `d3` (7.x)
**Website**: https://d3js.org/

**Pros**:
- ✅ **Maximum flexibility**: Full control over every pixel
- ✅ **Custom visualizations**: Build anything imaginable
- ✅ **Industry standard**: Largest ecosystem
- ✅ **Svelte-friendly**: Direct DOM manipulation works well

**Cons**:
- ❌ **High development time**: Build charts from scratch
- ❌ **Steep learning curve**: Complex API
- ❌ **No built-in interactions**: Must code zoom, tooltips manually
- ❌ **Maintenance burden**: Custom code requires ongoing support

**Use Cases**:
- Unique, bespoke visualizations
- Interactive network graphs (offender relationships)
- Custom geographic visualizations

**Recommendation**: Use sparingly for specialized visualizations only

---

#### Option 3: Layercake (Svelte-Native)

**Library**: `layercake`
**Website**: https://layercake.graphics/

**Pros**:
- ✅ **Svelte-native**: Idiomatic Svelte components
- ✅ **Lightweight**: Small bundle size
- ✅ **Composable**: Build charts from primitives
- ✅ **SSR support**: Server-side rendering ready

**Cons**:
- ❌ **Limited chart types**: Fewer pre-built options
- ❌ **Smaller ecosystem**: Fewer examples/templates
- ❌ **Manual interactions**: Must implement zoom, tooltips
- ❌ **Not designed for large datasets**: Performance issues >10k points

**Use Cases**:
- Simple charts (basic bar/line)
- Custom dashboards with unique styling
- SSR-critical applications

**Recommendation**: Use for simple charts if ECharts is overkill

---

#### Option 4: Chart.js (via svelte-chartjs)

**Library**: `svelte-chartjs`
**Website**: https://www.chartjs.org/

**Pros**:
- ✅ **Simple API**: Easy to get started
- ✅ **Good documentation**: Extensive examples
- ✅ **Popular**: Large community

**Cons**:
- ❌ **Limited interactivity**: Basic zoom/pan only
- ❌ **Performance**: Struggles with >5k data points
- ❌ **Fewer chart types**: Missing heatmaps, graphs, trees
- ❌ **Canvas only**: No SVG export

**Recommendation**: Not suitable for enforcement data analytics

---

### Recommended Stack

**Primary**: Apache ECharts (via `svelte-echarts`)
- All standard charts (bar, line, pie, scatter, heatmap)
- Time series analysis
- Geographic visualizations
- Multi-dimensional comparisons

**Secondary**: D3.js (custom)
- Network graphs (offender relationships, if needed)
- Highly specialized visualizations

**Tables**: TanStack Table
- Already in use for Cases/Notices/Offenders
- Fast client-side operations
- Export to CSV/Excel

---

## 📈 Part 2: Report Specifications (The "What")

### Report Categories

Based on the enforcement data model (Cases, Notices, Offenders, Agencies, Legislation), we define 6 report categories:

---

### 1. **Enforcement Trends Dashboard** (Primary Report)

**Route**: `/reports` (landing page)
**Description**: High-level overview of enforcement activity trends
**Target Users**: General public, journalists, researchers

**Visualizations**:

#### Chart 1.1: Cases Over Time (Line Chart)
- **X-axis**: Date (monthly buckets for last 12 months, quarterly for 3+ years)
- **Y-axis**: Number of cases
- **Series**: Split by result (conviction, not guilty, withdrawn)
- **Interaction**: Click month → drill down to cases that month
- **Data Source**: `cases` table, `offence_action_date` field

```typescript
// TanStack DB query
const casesOverTime = db.query((q) => {
  const cases = q.cases.all()
  return groupByMonth(cases, 'offence_action_date')
})
```

#### Chart 1.2: Notices Over Time (Line Chart)
- **X-axis**: Date
- **Y-axis**: Number of notices
- **Series**: Split by notice type (Improvement, Prohibition)
- **Data Source**: `notices` table, `notice_date` field

#### Chart 1.3: Top 10 Offenders by Fine Amount (Horizontal Bar Chart)
- **X-axis**: Total fines (£)
- **Y-axis**: Offender name
- **Interaction**: Click bar → offender detail page
- **Data Source**: Aggregate `cases.offence_fine` grouped by `offender_id`

#### Chart 1.4: Enforcement by Agency (Pie Chart)
- **Slices**: Agency name
- **Values**: Case count or total fines (toggle)
- **Interaction**: Click slice → agency-specific report
- **Data Source**: `cases` table, join `agencies`

#### Chart 1.5: Fine Distribution (Histogram)
- **X-axis**: Fine amount ranges (£0-5k, £5k-10k, £10k-25k, £25k-50k, £50k-100k, £100k+)
- **Y-axis**: Number of cases
- **Data Source**: `cases.offence_fine` bucketed

**Summary Stats** (Stat Cards at Top):
- Total Cases (last 12 months)
- Total Fines Issued (£)
- Most Common Breach Type
- Most Active Agency
- Average Fine Amount
- Median Fine Amount

**Filters** (Apply to All Charts):
- Date range picker
- Agency selector (multi-select)
- Result type (conviction/not guilty/all)
- Fine range slider (£0 - £1M)

**Export Options**:
- Download all charts as PNG
- Export filtered data as CSV
- Generate PDF report

---

### 2. **Offenders Report** (Deep Dive)

**Route**: `/reports/offenders`
**Description**: Detailed offender analytics
**Target Users**: Compliance professionals, legal researchers

**Visualizations**:

#### Chart 2.1: Repeat Offenders (Table)
- **Columns**: Offender Name, Total Cases, Total Notices, Total Fines, First Offence, Latest Offence
- **Sort**: By total cases (descending)
- **Filter**: Minimum cases threshold (slider: 2-10+)
- **Data Source**: Aggregate `cases` and `notices` by `offender_id`

```typescript
// TanStack DB query
const repeatOffenders = db.query((q) => {
  const cases = q.cases.all()
  const grouped = groupBy(cases, 'offender_id')
  return Object.entries(grouped)
    .map(([offenderId, cases]) => ({
      offenderId,
      totalCases: cases.length,
      totalFines: sum(cases, 'offence_fine'),
      firstOffence: min(cases, 'offence_action_date'),
      latestOffence: max(cases, 'offence_action_date')
    }))
    .filter(o => o.totalCases >= minCasesThreshold)
    .sort((a, b) => b.totalCases - a.totalCases)
})
```

#### Chart 2.2: Offender Types Distribution (Pie Chart)
- **Slices**: Business type (Limited Company, Sole Trader, Partnership, Public Body)
- **Values**: Case count or total fines (toggle)
- **Data Source**: `offenders.business_type`

#### Chart 2.3: Offenders by Sector (Bar Chart)
- **X-axis**: Sector (Construction, Manufacturing, Healthcare, etc.)
- **Y-axis**: Number of offenders
- **Data Source**: `offenders.industry_sector`

#### Chart 2.4: Geographic Heatmap (Map Visualization)
- **Map**: UK map with postcode areas
- **Color intensity**: Number of offenders per area
- **Interaction**: Click region → list offenders in that area
- **Data Source**: `offenders.postcode` (aggregate by first 2-3 chars)

**Note**: For heatmaps, consider using ECharts' built-in map component or integrate Mapbox/Leaflet.

#### Chart 2.5: Offender Recidivism Timeline (Gantt Chart)
- **X-axis**: Timeline (years)
- **Y-axis**: Top 20 repeat offenders
- **Marks**: Dots for each offence
- **Color**: Result (conviction = red, not guilty = green)
- **Data Source**: `cases` filtered for repeat offenders

**Filters**:
- Business type
- Sector
- Geographic region (county/postcode)
- Date range
- Minimum cases threshold

---

### 3. **Sector Analysis Report**

**Route**: `/reports/sectors`
**Description**: Enforcement patterns by industry sector
**Target Users**: Trade associations, industry consultants, compliance officers

**Visualizations**:

#### Chart 3.1: Cases by Sector (Stacked Bar Chart)
- **X-axis**: Sector
- **Y-axis**: Number of cases
- **Stack**: Result type (conviction, not guilty, withdrawn)
- **Data Source**: `offenders.industry_sector` joined with `cases`

#### Chart 3.2: Average Fine by Sector (Horizontal Bar Chart)
- **X-axis**: Average fine (£)
- **Y-axis**: Sector
- **Sort**: Descending by average
- **Data Source**: Aggregate `cases.offence_fine` by sector

#### Chart 3.3: Most Common Breaches by Sector (Heatmap)
- **X-axis**: Breach type
- **Y-axis**: Sector
- **Color intensity**: Frequency of breach in sector
- **Data Source**: `cases.offence_breaches` (parsed/categorized)

#### Chart 3.4: Sector Trend Over Time (Multi-Line Chart)
- **X-axis**: Date (quarterly)
- **Y-axis**: Number of cases
- **Series**: Top 5 sectors (separate line for each)
- **Data Source**: `cases` grouped by sector and date

**Filters**:
- Select sectors (multi-select)
- Date range
- Breach type

---

### 4. **Agency Performance Report**

**Route**: `/reports/agencies`
**Description**: Enforcement activity by regulator
**Target Users**: Policy makers, researchers, agencies themselves

**Visualizations**:

#### Chart 4.1: Agency Activity Over Time (Stacked Area Chart)
- **X-axis**: Date (quarterly)
- **Y-axis**: Number of cases
- **Stack**: Agency name
- **Data Source**: `cases.agency_id` over time

#### Chart 4.2: Agency Enforcement Intensity (Bubble Chart)
- **X-axis**: Total cases
- **Y-axis**: Average fine (£)
- **Bubble size**: Total fines issued
- **Color**: Agency
- **Data Source**: Aggregate by agency

#### Chart 4.3: Notice vs. Case Ratio by Agency (Grouped Bar Chart)
- **X-axis**: Agency
- **Y-axis**: Count
- **Bars**: Two bars per agency (notices, cases)
- **Data Source**: Count from `cases` and `notices` by agency

#### Chart 4.4: Agency Case Outcomes (Stacked 100% Bar Chart)
- **X-axis**: Agency
- **Y-axis**: Percentage (0-100%)
- **Stack**: Result type (conviction, not guilty, withdrawn)
- **Data Source**: `cases.offence_result` grouped by agency

**Filters**:
- Select agencies (multi-select)
- Date range

---

### 5. **Legislation Breach Analysis Report**

**Route**: `/reports/legislation`
**Description**: Which laws are most commonly breached
**Target Users**: Legal professionals, policy makers

**Visualizations**:

#### Chart 5.1: Top 20 Breached Regulations (Horizontal Bar Chart)
- **X-axis**: Number of cases
- **Y-axis**: Regulation (e.g., "HSWA 1974 Section 2(1)")
- **Data Source**: Parse `cases.offence_breaches` field

**Note**: This requires natural language processing or structured breach categorization. Consider using AI to extract regulation references from breach text.

#### Chart 5.2: Breach Severity Distribution (Pie Chart)
- **Slices**: Severity (High, Medium, Low)
- **Values**: Case count
- **Data Source**: Classify breaches by fine amount or result

#### Chart 5.3: Legislative Trends Over Time (Line Chart)
- **X-axis**: Date (quarterly)
- **Y-axis**: Number of breaches
- **Series**: Top 5 most breached regulations
- **Data Source**: Breach occurrences over time

**Filters**:
- Act/Regulation selector
- Severity level
- Date range

---

### 6. **Financial Impact Report**

**Route**: `/reports/financial`
**Description**: Economic impact of enforcement
**Target Users**: Economists, policy analysts, media

**Visualizations**:

#### Chart 6.1: Total Fines Over Time (Area Chart)
- **X-axis**: Date (monthly)
- **Y-axis**: Total fines (£)
- **Fill**: Area under curve
- **Data Source**: Sum `cases.offence_fine` by month

#### Chart 6.2: Fine vs. Costs Breakdown (Grouped Bar Chart)
- **X-axis**: Year
- **Y-axis**: Amount (£)
- **Bars**: Fines (blue), Costs (orange)
- **Data Source**: Sum `offence_fine` and `offence_costs` by year

#### Chart 6.3: Fine Distribution by Amount (Box Plot)
- **X-axis**: Year
- **Y-axis**: Fine amount (£)
- **Box**: Min, Q1, Median, Q3, Max
- **Data Source**: `cases.offence_fine` statistical distribution

#### Chart 6.4: Cumulative Financial Impact (Waterfall Chart)
- **X-axis**: Categories (Previous Total, New Fines, New Costs, Current Total)
- **Y-axis**: Amount (£)
- **Data Source**: Running totals

**Filters**:
- Date range
- Include/exclude costs
- Agency
- Sector

---

## 🏗️ Technical Implementation

### Architecture Overview

```
┌─────────────────────────────────────────────────────────┐
│                    PostgreSQL Database                   │
│              (Source of Truth - Historical Data)         │
└────────────────────────┬────────────────────────────────┘
                         │
                         │ ElectricSQL Logical Replication
                         ▼
┌─────────────────────────────────────────────────────────┐
│                   ElectricSQL Sync Service               │
│            - Shape API (recent data only)                │
│            - OR: Traditional API for aggregations        │
└────────────────────────┬────────────────────────────────┘
                         │
                         │ HTTP / WebSocket
                         ▼
┌─────────────────────────────────────────────────────────┐
│                     Browser / Client                     │
│                                                          │
│  ┌────────────────────────────────────────────────┐     │
│  │         TanStack DB (Local Database)            │     │
│  │  - Cases, Notices, Offenders (raw data)        │     │
│  │  - Client-side aggregations for reports        │     │
│  └──────────────────────┬─────────────────────────┘     │
│                         │                                │
│                         │ Reactive Queries               │
│                         ▼                                │
│  ┌────────────────────────────────────────────────┐     │
│  │          Report Computation Layer               │     │
│  │  - groupBy, aggregate, filter utilities        │     │
│  │  - Chart data transformations                  │     │
│  └──────────────────────┬─────────────────────────┘     │
│                         │                                │
│                         │ Computed Data                  │
│                         ▼                                │
│  ┌────────────────────────────────────────────────┐     │
│  │         Apache ECharts Components               │     │
│  │  - Interactive charts                          │     │
│  │  - Drill-down capabilities                     │     │
│  │  - Export (PNG, SVG, PDF)                      │     │
│  └────────────────────────────────────────────────┘     │
│                                                          │
└─────────────────────────────────────────────────────────┘
```

### Data Strategy: Hybrid Approach

**Challenge**: Reports require aggregations over ALL historical data (potentially 50k+ records), but local sync is optimized for recent data only.

**Solution**: Hybrid approach combining local computation and backend aggregation

#### Strategy A: Client-Side Aggregation (Preferred for Recent Data)

**Use Case**: Last 12 months, user-driven drill-downs

**Pros**:
- ✅ Instant updates (no network latency)
- ✅ Full interactivity (filters, drill-downs)
- ✅ Works offline
- ✅ Consistent with local-first philosophy

**Cons**:
- ❌ Limited to synced data (not full historical dataset)
- ❌ Complex aggregations may be slow (>10k records)

**Implementation**:
```typescript
// frontend/src/lib/reports/aggregations.ts
import { get } from 'svelte/store'
import { cachedCases } from '$lib/electric/sync-cases'

export function casesOverTime(period: 'month' | 'quarter' | 'year') {
  const cases = get(cachedCases)

  // Group by time period
  const grouped = cases.reduce((acc, c) => {
    const key = formatDate(c.offence_action_date, period)
    if (!acc[key]) acc[key] = []
    acc[key].push(c)
    return acc
  }, {} as Record<string, Case[]>)

  // Return chart-ready data
  return Object.entries(grouped).map(([date, cases]) => ({
    date,
    count: cases.length,
    totalFines: cases.reduce((sum, c) => sum + (c.offence_fine || 0), 0)
  }))
}

export function topOffendersByFines(limit = 10) {
  const cases = get(cachedCases)

  // Group by offender
  const byOffender = cases.reduce((acc, c) => {
    const id = c.offender_id
    if (!acc[id]) {
      acc[id] = {
        offenderId: id,
        offenderName: c.offender?.name || 'Unknown',
        totalFines: 0,
        caseCount: 0
      }
    }
    acc[id].totalFines += c.offence_fine || 0
    acc[id].caseCount++
    return acc
  }, {} as Record<string, any>)

  // Sort and limit
  return Object.values(byOffender)
    .sort((a, b) => b.totalFines - a.totalFines)
    .slice(0, limit)
}
```

#### Strategy B: Backend API Aggregation (For Full Historical Analysis)

**Use Case**: Multi-year trends, comprehensive sector analysis

**Pros**:
- ✅ Access to complete historical dataset
- ✅ Fast aggregation (PostgreSQL is optimized for this)
- ✅ Reduce client memory usage

**Cons**:
- ❌ Requires network request (not instant)
- ❌ Doesn't work offline
- ❌ Requires building/maintaining API endpoints

**Implementation**:
```elixir
# Backend: lib/ehs_enforcement_web/controllers/api/reports_controller.ex
defmodule EhsEnforcementWeb.Api.ReportsController do
  use EhsEnforcementWeb, :controller

  def cases_over_time(conn, %{"period" => period} = params) do
    # Use Ash queries for aggregation
    cases = EhsEnforcement.Enforcement.Case
    |> Ash.Query.new()
    |> filter_by_date_range(params)
    |> Ash.read!()

    # Group by time period using Elixir (or raw SQL for performance)
    grouped = Enum.group_by(cases, fn case ->
      bucket_by_period(case.offence_action_date, period)
    end)

    # Return aggregated data
    result = Enum.map(grouped, fn {date, cases} ->
      %{
        date: date,
        count: length(cases),
        total_fines: Enum.sum_by(cases, & &1.offence_fine || 0)
      }
    end)

    json(conn, result)
  end

  def top_offenders(conn, %{"limit" => limit}) do
    # Raw SQL for performance on large datasets
    query = """
    SELECT
      o.id,
      o.name,
      COUNT(c.id) as case_count,
      SUM(c.offence_fine) as total_fines
    FROM offenders o
    JOIN cases c ON c.offender_id = o.id
    GROUP BY o.id, o.name
    ORDER BY total_fines DESC
    LIMIT $1
    """

    {:ok, %{rows: rows}} = Ecto.Adapters.SQL.query(
      EhsEnforcement.Repo,
      query,
      [limit]
    )

    result = Enum.map(rows, fn [id, name, count, fines] ->
      %{
        offender_id: id,
        offender_name: name,
        case_count: count,
        total_fines: fines
      }
    end)

    json(conn, result)
  end
end
```

```typescript
// Frontend: lib/query/reports.ts
import { createQuery } from '@tanstack/svelte-query'

export function useCasesOverTimeQuery(period: 'month' | 'quarter' | 'year') {
  return createQuery({
    queryKey: ['reports', 'cases-over-time', period],
    queryFn: async () => {
      const response = await fetch(
        `/api/public/reports/cases-over-time?period=${period}`
      )
      return response.json()
    },
    staleTime: 1000 * 60 * 60, // 1 hour (reports don't change often)
  })
}
```

#### Recommended Hybrid Approach

**Recent Data (Last 12 Months)**: Use client-side aggregation from TanStack DB
- Instant updates
- Full interactivity
- Default view for most users

**Historical Data (Multi-Year)**: Use backend API aggregation
- Toggled by user ("View Full History" button)
- Pre-computed, cached on backend
- Generate on-demand with loading indicator

**Implementation**:
```svelte
<script lang="ts">
  import { useCasesOverTimeQuery } from '$lib/query/reports'
  import { casesOverTime } from '$lib/reports/aggregations'
  import { Chart } from 'svelte-echarts'

  let useFullHistory = false

  // Client-side (recent data)
  $: recentData = casesOverTime('month')

  // Backend API (full history)
  const fullHistoryQuery = useCasesOverTimeQuery('month')
  $: fullData = $fullHistoryQuery.data

  $: chartData = useFullHistory ? fullData : recentData
</script>

<div class="report-controls">
  <button on:click={() => useFullHistory = !useFullHistory}>
    {useFullHistory ? 'Show Recent (Last 12 Months)' : 'Show Full History'}
  </button>
</div>

<Chart option={buildChartOption(chartData)} />
```

---

### Component Structure

**Reusable Report Components**:

```
frontend/src/lib/components/reports/
├── ReportLayout.svelte          # Common report page layout
├── FilterPanel.svelte           # Date range, agency, sector filters
├── ExportControls.svelte        # Download PNG, CSV, PDF buttons
├── StatCard.svelte              # Summary statistic card
├── charts/
│   ├── LineChart.svelte         # Wrapper for ECharts line chart
│   ├── BarChart.svelte          # Wrapper for ECharts bar chart
│   ├── PieChart.svelte          # Wrapper for ECharts pie chart
│   ├── HeatmapChart.svelte      # Wrapper for ECharts heatmap
│   ├── ScatterChart.svelte      # Wrapper for ECharts scatter
│   └── AreaChart.svelte         # Wrapper for ECharts area chart
└── tables/
    ├── AggregateTable.svelte    # Table for aggregated data
    └── DataExportButton.svelte  # CSV/Excel export
```

**Page Structure**:

```
frontend/src/routes/reports/
├── +page.svelte                 # Main reports dashboard (Chart 1.1-1.5)
├── offenders/
│   └── +page.svelte             # Offenders report (Chart 2.1-2.5)
├── sectors/
│   └── +page.svelte             # Sector analysis (Chart 3.1-3.4)
├── agencies/
│   └── +page.svelte             # Agency performance (Chart 4.1-4.4)
├── legislation/
│   └── +page.svelte             # Legislation breaches (Chart 5.1-5.3)
└── financial/
    └── +page.svelte             # Financial impact (Chart 6.1-6.4)
```

---

### Chart Component Example

```svelte
<!-- frontend/src/lib/components/reports/charts/LineChart.svelte -->
<script lang="ts">
  import { Chart } from 'svelte-echarts'
  import { init } from 'echarts/core'
  import { LineChart as ELineChart } from 'echarts/charts'
  import {
    TitleComponent,
    TooltipComponent,
    GridComponent,
    LegendComponent
  } from 'echarts/components'
  import { CanvasRenderer } from 'echarts/renderers'
  import type { EChartsOption } from 'echarts'

  // Register only what we need (tree-shaking)
  init([
    ELineChart,
    TitleComponent,
    TooltipComponent,
    GridComponent,
    LegendComponent,
    CanvasRenderer
  ])

  export let title: string
  export let data: { date: string; value: number }[]
  export let height = '400px'
  export let onChartClick: ((params: any) => void) | undefined = undefined

  $: option: EChartsOption = {
    title: {
      text: title,
      left: 'center'
    },
    tooltip: {
      trigger: 'axis',
      formatter: (params: any) => {
        const point = params[0]
        return `${point.name}<br/>${point.seriesName}: ${point.value}`
      }
    },
    xAxis: {
      type: 'category',
      data: data.map(d => d.date),
      axisLabel: {
        rotate: 45
      }
    },
    yAxis: {
      type: 'value'
    },
    series: [{
      name: 'Count',
      type: 'line',
      data: data.map(d => d.value),
      smooth: true,
      areaStyle: {
        opacity: 0.1
      }
    }],
    grid: {
      bottom: 80  // Space for rotated labels
    }
  }

  function handleChartClick(event: any) {
    if (onChartClick) {
      onChartClick(event)
    }
  }
</script>

<Chart
  {option}
  style="height: {height};"
  on:click={handleChartClick}
/>
```

**Usage**:
```svelte
<script lang="ts">
  import LineChart from '$lib/components/reports/charts/LineChart.svelte'
  import { casesOverTime } from '$lib/reports/aggregations'

  $: chartData = casesOverTime('month')

  function handleDrillDown(event: any) {
    // Navigate to cases for clicked month
    const month = event.name
    goto(`/cases?month=${month}`)
  }
</script>

<LineChart
  title="Cases Over Time"
  data={chartData}
  onChartClick={handleDrillDown}
/>
```

---

## 🎨 Design & UX Considerations

### Report Dashboard Layout

```
┌──────────────────────────────────────────────────────────┐
│  📊 Enforcement Trends Dashboard                         │
│  ┌────────────────────────────────────────────────────┐  │
│  │  Filters: [Date Range] [Agency] [Result Type]     │  │
│  │           [Export: PNG | CSV | PDF]               │  │
│  └────────────────────────────────────────────────────┘  │
│                                                          │
│  ┌─────┐  ┌─────┐  ┌─────┐  ┌─────┐  ┌─────┐          │
│  │Total│  │Total│  │Most │  │Most │  │Avg  │          │
│  │Cases│  │Fines│  │Breach│ │Active│ │Fine │          │
│  │ 427 │  │ £5M │  │HSWA │  │ HSE │  │£11k │          │
│  └─────┘  └─────┘  └─────┘  └─────┘  └─────┘          │
│                                                          │
│  ┌────────────────────────────────────────────────────┐  │
│  │  Cases Over Time (Last 12 Months)                 │  │
│  │  [Line Chart with Drill-Down]                     │  │
│  │                                                    │  │
│  │  📈 Interactive Chart Area                        │  │
│  │                                                    │  │
│  └────────────────────────────────────────────────────┘  │
│                                                          │
│  ┌─────────────────────┐  ┌─────────────────────────┐   │
│  │  Top 10 Offenders   │  │  Enforcement by Agency  │   │
│  │  [Bar Chart]        │  │  [Pie Chart]            │   │
│  │                     │  │                         │   │
│  └─────────────────────┘  └─────────────────────────┘   │
│                                                          │
│  ┌────────────────────────────────────────────────────┐  │
│  │  Fine Distribution (Histogram)                     │  │
│  │  [Bar Chart with Buckets]                          │  │
│  └────────────────────────────────────────────────────┘  │
└──────────────────────────────────────────────────────────┘
```

### Responsive Design

**Desktop** (1200px+):
- Two-column layout for charts
- Full filter panel visible
- Tooltips on hover

**Tablet** (768px - 1199px):
- Single column layout
- Collapsible filter panel
- Touch-friendly chart interactions

**Mobile** (< 768px):
- Single column, stacked charts
- Simplified charts (fewer data points)
- Bottom sheet filter panel
- Tap interactions instead of hover

---

## 📦 Implementation Tasks

### Phase 6A: Setup & Infrastructure (Week 1)

**Day 1-2: Library Installation & Setup**
- [ ] Install Apache ECharts
  ```bash
  cd frontend
  npm install echarts svelte-echarts
  ```
- [ ] Install types
  ```bash
  npm install -D @types/echarts
  ```
- [ ] Create base chart components
  - [ ] `LineChart.svelte`
  - [ ] `BarChart.svelte`
  - [ ] `PieChart.svelte`
  - [ ] `AreaChart.svelte`
- [ ] Test basic chart rendering

**Day 3: Aggregation Utilities**
- [ ] Create `/frontend/src/lib/reports/aggregations.ts`
- [ ] Implement helper functions:
  - [ ] `groupByMonth()`, `groupByQuarter()`, `groupByYear()`
  - [ ] `sumBy()`, `averageBy()`, `medianBy()`
  - [ ] `topN()`, `bottomN()`
  - [ ] `bucketByRange()` (for histograms)
- [ ] Write unit tests for aggregation functions

**Day 4-5: Backend API Endpoints (If Needed)**
- [ ] Create `/lib/ehs_enforcement_web/controllers/api/reports_controller.ex`
- [ ] Implement endpoints:
  - [ ] `GET /api/public/reports/cases-over-time?period=month`
  - [ ] `GET /api/public/reports/top-offenders?limit=10`
  - [ ] `GET /api/public/reports/sector-breakdown`
  - [ ] `GET /api/public/reports/agency-performance`
- [ ] Add to router
- [ ] Test endpoints with curl/Postman

---

### Phase 6B: Main Reports Dashboard (Week 2)

**Day 6-7: Layout & Filters**
- [ ] Create `/frontend/src/routes/reports/+page.svelte`
- [ ] Build report layout component
- [ ] Implement filter panel
  - [ ] Date range picker (start/end dates)
  - [ ] Agency multi-select
  - [ ] Result type selector
  - [ ] Fine range slider
  - [ ] "Apply Filters" button
- [ ] Create stat cards component
- [ ] Test responsive layout

**Day 8: Chart 1.1 - Cases Over Time**
- [ ] Query data (client-side or API)
- [ ] Transform data for ECharts
- [ ] Render line chart
- [ ] Implement drill-down click handler
- [ ] Test interactivity

**Day 9: Charts 1.2-1.5**
- [ ] Chart 1.2: Notices Over Time (line)
- [ ] Chart 1.3: Top 10 Offenders (horizontal bar)
- [ ] Chart 1.4: Enforcement by Agency (pie)
- [ ] Chart 1.5: Fine Distribution (histogram)
- [ ] Test all charts together

**Day 10: Export Functionality**
- [ ] Implement PNG export (ECharts built-in)
- [ ] Implement CSV export (TanStack Table)
- [ ] Implement PDF export (consider jsPDF or server-side)
- [ ] Test exports on all charts

---

### Phase 6C: Specialized Reports (Week 3)

**Day 11: Offenders Report**
- [ ] Create `/frontend/src/routes/reports/offenders/+page.svelte`
- [ ] Implement Chart 2.1: Repeat Offenders Table
- [ ] Implement Chart 2.2: Offender Types Pie
- [ ] Implement Chart 2.3: Sectors Bar Chart
- [ ] Implement Chart 2.4: Geographic Heatmap (consider Mapbox)
- [ ] Implement Chart 2.5: Recidivism Timeline

**Day 12: Sector Analysis Report**
- [ ] Create `/frontend/src/routes/reports/sectors/+page.svelte`
- [ ] Implement all sector charts (3.1-3.4)
- [ ] Add sector-specific filters

**Day 13: Agency Performance Report**
- [ ] Create `/frontend/src/routes/reports/agencies/+page.svelte`
- [ ] Implement all agency charts (4.1-4.4)
- [ ] Add agency comparison features

**Day 14-15: Financial Impact Report**
- [ ] Create `/frontend/src/routes/reports/financial/+page.svelte`
- [ ] Implement financial charts (6.1-6.4)
- [ ] Add currency formatting throughout
- [ ] Test with large numbers (£millions)

---

### Phase 6D: Testing & Polish (Week 4)

**Day 16: Performance Testing**
- [ ] Test chart rendering with 1k, 10k, 50k data points
- [ ] Optimize slow aggregations
- [ ] Test memory usage
- [ ] Add loading states for backend API calls
- [ ] Test offline capability (client-side aggregations)

**Day 17: UX Testing**
- [ ] Test drill-down interactions
- [ ] Test filter combinations
- [ ] Test export functionality
- [ ] Test responsive design (mobile, tablet, desktop)
- [ ] Accessibility audit (keyboard navigation, screen readers)

**Day 18: Documentation**
- [ ] Document report types and purpose
- [ ] Create user guide for report navigation
- [ ] Document API endpoints (if created)
- [ ] Update session log

**Day 19-20: Fixes & Enhancements**
- [ ] Address issues found in testing
- [ ] Refine chart styling (colors, fonts, spacing)
- [ ] Add tooltips and help text
- [ ] Sprint demo preparation

---

## 🧪 Testing Strategy

### Unit Tests (Vitest)
```typescript
// frontend/src/lib/reports/aggregations.test.ts
import { describe, it, expect } from 'vitest'
import { groupByMonth, topN } from './aggregations'

describe('groupByMonth', () => {
  it('groups cases by month correctly', () => {
    const cases = [
      { offence_action_date: '2024-01-15', offence_fine: 1000 },
      { offence_action_date: '2024-01-25', offence_fine: 2000 },
      { offence_action_date: '2024-02-10', offence_fine: 3000 }
    ]

    const result = groupByMonth(cases, 'offence_action_date')

    expect(result).toEqual([
      { date: '2024-01', count: 2, totalFines: 3000 },
      { date: '2024-02', count: 1, totalFines: 3000 }
    ])
  })
})
```

### Integration Tests (Playwright)
```typescript
// frontend/tests/e2e/reports.spec.ts
import { test, expect } from '@playwright/test'

test.describe('Reports Dashboard', () => {
  test('loads and displays charts', async ({ page }) => {
    await page.goto('/reports')

    // Check stat cards
    await expect(page.locator('[data-testid="stat-total-cases"]')).toBeVisible()
    await expect(page.locator('[data-testid="stat-total-fines"]')).toBeVisible()

    // Check charts render
    await expect(page.locator('[data-testid="chart-cases-over-time"]')).toBeVisible()
    await expect(page.locator('[data-testid="chart-top-offenders"]')).toBeVisible()
  })

  test('drill-down navigation works', async ({ page }) => {
    await page.goto('/reports')

    // Click a data point on line chart
    await page.click('[data-testid="chart-cases-over-time"] canvas')

    // Should navigate to cases page with filter
    await expect(page).toHaveURL(/\/cases\?month=/)
  })

  test('export functionality works', async ({ page }) => {
    await page.goto('/reports')

    // Click export PNG button
    const downloadPromise = page.waitForEvent('download')
    await page.click('[data-testid="export-png-button"]')

    const download = await downloadPromise
    expect(download.suggestedFilename()).toMatch(/report.*\.png/)
  })
})
```

---

## 📊 Success Metrics

### Performance Targets
- [ ] Chart rendering: <500ms for 1k data points, <2s for 10k points
- [ ] Aggregation: <100ms client-side for recent data (last 12 months)
- [ ] Backend API: <1s for full historical aggregation
- [ ] Export: <3s for PNG, <5s for PDF

### User Experience
- [ ] All charts interactive (zoom, pan, click)
- [ ] Filters apply instantly (<200ms)
- [ ] Responsive design works on mobile/tablet/desktop
- [ ] Accessibility: WCAG 2.1 AA compliant
- [ ] Exports work reliably

### Feature Completeness
- [ ] 6 report types implemented
- [ ] 25+ unique charts/visualizations
- [ ] Drill-down navigation from charts to detail pages
- [ ] Export to PNG, CSV, PDF working

---

## 🚀 Future Enhancements

### Advanced Features (Post-MVP)
1. **Scheduled Reports**: Email weekly/monthly reports to registered users
2. **Custom Report Builder**: Drag-and-drop interface to build custom reports
3. **AI Insights**: LLM-generated commentary on trends (e.g., "Asbestos cases increased 45% in Q3")
4. **Predictive Analytics**: Forecast future enforcement trends using time series models
5. **Comparative Analysis**: Compare current period vs. previous period with % change indicators
6. **Alert System**: Notify users when specific thresholds met (e.g., "Fines exceeded £100k this month")
7. **Embedded Reports**: Allow embedding charts on external websites (iframe)
8. **Real-time Updates**: Use ElectricSQL to update charts in real-time as new cases added

### Additional Chart Types
- Treemap (hierarchical sector/subsector breakdowns)
- Sankey diagram (flow from breach → result → fine amount)
- Network graph (offender relationships, if duplicate detection exists)
- 3D visualizations (fine amount vs. case count vs. time)

---

## 📚 Resources

### Documentation
- **ECharts**: https://echarts.apache.org/en/index.html
- **ECharts Examples**: https://echarts.apache.org/examples/en/index.html
- **svelte-echarts**: https://github.com/yhpgi/svelte-echarts
- **TanStack Table**: https://tanstack.com/table/latest (already in use)

### Tutorials
- [ECharts Getting Started](https://echarts.apache.org/handbook/en/get-started/)
- [Building Interactive Dashboards with ECharts](https://echarts.apache.org/handbook/en/concepts/chart-types/)
- [Svelte + ECharts Integration](https://svelte.dev/repl/example)

### Design Inspiration
- [Observable HQ](https://observablehq.com/) - Data visualization examples
- [Plotly Dash](https://plotly.com/examples/) - Report dashboard layouts
- [Tableau Public](https://public.tableau.com/gallery/) - Professional report designs

---

## ✅ Recommended Next Steps

1. **Install Apache ECharts** in frontend (`npm install echarts svelte-echarts`)
2. **Create base chart components** (`LineChart.svelte`, `BarChart.svelte`, `PieChart.svelte`)
3. **Implement aggregation utilities** (`lib/reports/aggregations.ts`)
4. **Build main reports dashboard** (`/routes/reports/+page.svelte`) with Chart 1.1-1.5
5. **Test with real data** from TanStack DB
6. **Iterate based on performance and UX**

**Estimated Total Time**: 3-4 weeks for full implementation (all 6 report types)

---

**Document Version**: 1.0
**Last Updated**: 2025-11-19
**Status**: Ready for Implementation
