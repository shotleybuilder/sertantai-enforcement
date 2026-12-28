import { createQuery } from '@tanstack/svelte-query';
import { PUBLIC_API_URL } from '$app/env/public';
import { authFetch } from '$lib/auth/client';

export interface DashboardStats {
	stats: {
		active_agencies: number;
		recent_cases: number;
		recent_notices: number;
		total_cases: number;
		total_notices: number;
		total_fines: string;
		total_costs: string;
		timeframe: string;
		period: string;
		total_legislation: number;
		acts_count: number;
		regulations_count: number;
		orders_count: number;
		acops_count: number;
	};
	recent_activity: Array<{
		type: string;
		record_type: string;
		is_case: boolean;
		regulator_id: string;
		date: string;
		organization: string;
		description: string;
		fine_amount: string;
		agency_link: string;
	}>;
	agency_stats: Array<{
		agency_id: string;
		agency_code?: string;
		agency_name: string;
		/** The period's counts and fines */
		case_count: number;
		notice_count: number;
		total_fines?: string | number;
		/** All time (metrics since 2026-12-28; absent in older rows) */
		all_case_count?: number;
		all_notice_count?: number;
		all_total_fines?: string | number;
		latest_case_date?: string | null;
		latest_notice_date?: string | null;
	}>;
	error?: string;
}

/**
 * Fetch dashboard statistics for a given time period and optional agency filter
 */
async function fetchDashboardStats(
	period: 'week' | 'month' | 'year',
	agencyId?: string
): Promise<DashboardStats> {
	const params = new URLSearchParams({ period });
	if (agencyId) {
		params.append('agency_id', agencyId);
	}

	const url = `${PUBLIC_API_URL}/api/public/dashboard/stats?${params}`;
	console.log('[Dashboard] Fetching:', url);

	const response = await authFetch(url);

	if (!response.ok) {
		console.error('[Dashboard] Fetch failed:', response.statusText);
		throw new Error(`Failed to fetch dashboard stats: ${response.statusText}`);
	}

	const data = await response.json();
	console.log('[Dashboard] Data received:', data);
	return data;
}

/**
 * TanStack Query hook for dashboard statistics
 * @param period - Time period for statistics (week, month, year)
 * @param agencyId - Optional agency ID to filter stats by specific agency
 */
export function useDashboardStats(period: 'week' | 'month' | 'year', agencyId?: string) {
	return createQuery({
		queryKey: ['dashboardStats', period, agencyId ?? 'all'],
		queryFn: () => fetchDashboardStats(period, agencyId),
		staleTime: 5 * 60 * 1000, // 5 minutes - stats are relatively stable
		gcTime: 10 * 60 * 1000 // 10 minutes - keep cached for quick navigation
	});
}
