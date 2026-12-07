import { describe, it, expect, vi, afterEach } from 'vitest';
import { chartTheme, watchTheme } from './theme';

const root = document.documentElement;

afterEach(() => {
	root.removeAttribute('style');
	root.removeAttribute('data-theme');
});

describe('chartTheme', () => {
	it('reads the kit tokens: the accent first, text and axes from ink, muted and line', () => {
		root.style.setProperty('--sx-accent', '#123456');
		root.style.setProperty('--sx-ink', '#111111');
		root.style.setProperty('--sx-muted', '#666666');
		root.style.setProperty('--sx-line', '#dddddd');
		const theme = chartTheme() as {
			color: string[];
			title: { textStyle: { color: string } };
			valueAxis: { axisLabel: { color: string }; axisLine: { lineStyle: { color: string } } };
		};
		expect(theme.color[0]).toBe('#123456');
		expect(theme.color).toHaveLength(8);
		expect(theme.title.textStyle.color).toBe('#111111');
		expect(theme.valueAxis.axisLabel.color).toBe('#666666');
		expect(theme.valueAxis.axisLine.lineStyle.color).toBe('#dddddd');
	});

	it('falls back to a palette colour without the kit', () => {
		expect((chartTheme() as { color: string[] }).color[0]).toBe('#5470c6');
	});
});

describe('watchTheme', () => {
	it('calls back when data-theme changes, and not after stop', async () => {
		const onChange = vi.fn();
		const stop = watchTheme(onChange);
		root.setAttribute('data-theme', 'dark');
		await Promise.resolve();
		expect(onChange).toHaveBeenCalledTimes(1);
		stop();
		root.setAttribute('data-theme', 'light');
		await Promise.resolve();
		expect(onChange).toHaveBeenCalledTimes(1);
	});
});
