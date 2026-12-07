import * as echarts from 'echarts/core';
import { LegacyGridContainLabel } from 'echarts/features';

// echarts 6 changed how grid.containLabel lays out the axes. The /reports
// charts keep the legacy containLabel layout (the Bar and Line charts set it).
echarts.use([LegacyGridContainLabel]);

// The other series keep echarts 5's palette; the first is the app's accent.
const SERIES = ['#91cc75', '#fac858', '#ee6666', '#73c0de', '#3ba272', '#fc8452', '#9a60b4'];

/**
 * The charts' theme from the design kit's tokens (`--sx-*`, set on `<html>` by
 * sertantai.css for the current light or dark theme), read at runtime because
 * echarts draws on a canvas, outside CSS: text and axes in the ink, muted and
 * line tokens, the main series in the accent. Hub liaison, 2026-12-07: kept
 * here until the kit has a chart mapping of its own.
 */
export function chartTheme(): object {
	const css = getComputedStyle(document.documentElement);
	const token = (name: string) => css.getPropertyValue(`--sx-${name}`).trim() || undefined;
	const ink = token('ink');
	const soft = token('ink-soft');
	const muted = token('muted');
	const line = token('line');
	const raised = token('raised');
	const axis = {
		axisLine: { lineStyle: { color: line } },
		axisTick: { lineStyle: { color: line } },
		axisLabel: { color: muted },
		splitLine: { lineStyle: { color: [line] } },
		nameTextStyle: { color: muted }
	};

	return {
		color: [token('accent') ?? '#5470c6', ...SERIES],
		backgroundColor: 'transparent',
		textStyle: { color: soft },
		title: { textStyle: { color: ink } },
		legend: { textStyle: { color: soft } },
		tooltip: { backgroundColor: raised, borderColor: line, textStyle: { color: ink } },
		categoryAxis: axis,
		valueAxis: axis,
		timeAxis: axis,
		logAxis: axis,
		pie: { itemStyle: { borderColor: raised } }
	};
}

/**
 * Calls `onChange` when the theme changes: a choice in the kit's ThemeToggle
 * (`data-theme` on `<html>`) or, on "system", the OS setting. Returns a stop.
 */
export function watchTheme(onChange: () => void): () => void {
	const observer = new MutationObserver(onChange);
	observer.observe(document.documentElement, { attributes: true, attributeFilter: ['data-theme'] });
	const media = window.matchMedia?.('(prefers-color-scheme: dark)');
	media?.addEventListener('change', onChange);
	return () => {
		observer.disconnect();
		media?.removeEventListener('change', onChange);
	};
}
