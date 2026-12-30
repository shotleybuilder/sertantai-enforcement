import js from '@eslint/js';
import tseslint from '@typescript-eslint/eslint-plugin';
import tsparser from '@typescript-eslint/parser';
import svelte from 'eslint-plugin-svelte';
import svelteParser from 'svelte-eslint-parser';

export default [
	js.configs.recommended,
	{
		files: ['**/*.ts', '**/*.svelte'],
		languageOptions: {
			parser: tsparser,
			parserOptions: {
				ecmaVersion: 2022,
				sourceType: 'module',
				extraFileExtensions: ['.svelte']
			},
			globals: {
				// Browser globals
				fetch: 'readonly',
				console: 'readonly',
				window: 'readonly',
				document: 'readonly',
				navigator: 'readonly',
				localStorage: 'readonly',
				sessionStorage: 'readonly',
				Response: 'readonly',
				Headers: 'readonly',
				URL: 'readonly',
				URLSearchParams: 'readonly',
				Storage: 'readonly'
			}
		},
		plugins: {
			'@typescript-eslint': tseslint
		},
		rules: {
			...tseslint.configs.recommended.rules,
			'@typescript-eslint/no-unused-vars': ['error', { argsIgnorePattern: '^_' }],
			'@typescript-eslint/no-explicit-any': 'warn',
			'@typescript-eslint/explicit-module-boundary-types': 'off',
			// TypeScript (and svelte-check) already report undefined names, with the
			// DOM and Node types; no-undef doesn't know them. typescript-eslint's advice.
			'no-undef': 'off'
		}
	},
	{
		files: ['**/*.svelte'],
		languageOptions: {
			parser: svelteParser,
			parserOptions: {
				parser: tsparser,
				ecmaVersion: 2022,
				sourceType: 'module'
			},
			globals: {
				// Browser globals for Svelte components
				fetch: 'readonly',
				console: 'readonly',
				window: 'readonly',
				document: 'readonly',
				navigator: 'readonly',
				localStorage: 'readonly',
				sessionStorage: 'readonly',
				Response: 'readonly',
				Headers: 'readonly',
				URL: 'readonly',
				URLSearchParams: 'readonly',
				Storage: 'readonly'
			}
		},
		plugins: {
			svelte
		},
		// The processor reads <!-- eslint-disable --> comments in markup
		processor: svelte.processors.svelte,
		rules: {
			...svelte.configs.recommended.rules,
			'svelte/no-at-html-tags': 'error',
			'svelte/no-target-blank': 'error',
			'svelte/valid-compile': 'error',
			// With the processor: honours <!-- eslint-disable --> comments in markup
			'svelte/comment-directive': 'error'
		}
	},
	{
		files: ['**/*.config.ts', '**/*.config.js', 'scripts/**/*.mjs'],
		languageOptions: {
			globals: {
				// Node.js globals for config files
				process: 'readonly',
				__dirname: 'readonly',
				__filename: 'readonly',
				module: 'readonly',
				require: 'readonly',
				console: 'readonly'
			}
		}
	},
	// Tenant code never imports admin code (admin-production-split.md §4.7)
	{
		files: ['src/routes/**', 'src/lib/**'],
		ignores: ['src/lib/admin/**'],
		rules: {
			'no-restricted-imports': [
				'error',
				{
					patterns: [
						{
							group: ['$lib/admin', '$lib/admin/*', '**/lib/admin/*', '**/routes-admin/*'],
							message: 'Admin code is for the admin build only (src/routes-admin).'
						}
					]
				}
			]
		}
	},
	{
		ignores: [
			'.svelte-kit/**',
			'build/**',
			'build-admin/**',
			'.svelte-kit-admin/**',
			'dist/**',
			'node_modules/**',
			'*.cjs',
			'test-results/**',
			'playwright-report/**'
		]
	}
];
