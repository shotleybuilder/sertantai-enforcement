<script lang="ts">
	// Stands in for the echarts components in tests: jsdom has no canvas.
	let { title = '' }: { title?: string } = $props();
</script>

<div data-testid="chart-stub">{title}</div>
