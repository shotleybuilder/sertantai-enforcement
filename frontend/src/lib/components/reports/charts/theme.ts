import * as echarts from 'echarts/core';
import { LegacyGridContainLabel } from 'echarts/features';

// echarts 6 changed the default palette and how grid.containLabel lays out the
// axes. The /reports charts keep echarts 5's look: its nine series colours, and
// the legacy containLabel layout (the Bar and Line charts set it).
echarts.use([LegacyGridContainLabel]);

export const THEME = 'reports-v5';

echarts.registerTheme(THEME, {
	color: [
		'#5470c6',
		'#91cc75',
		'#fac858',
		'#ee6666',
		'#73c0de',
		'#3ba272',
		'#fc8452',
		'#9a60b4',
		'#ea7ccc'
	]
});
