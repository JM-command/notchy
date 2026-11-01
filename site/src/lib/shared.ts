export const appName = 'Notchy';
export const siteUrl = 'https://notchy.irixiagroup.ch';
export const docsRoute = '/docs';

export const gitConfig = {
	user: 'JM-command',
	repo: 'notchy',
	branch: 'main',
} as const satisfies { user: string; repo: string; branch: string };

export const githubUrl = `https://github.com/${gitConfig.user}/${gitConfig.repo}`;
export const releasesUrl = `${githubUrl}/releases/latest`;

export function encodeMarkdownUrl(slugs: string[], locale?: string) {
	const segments = [...slugs];
	if (segments.length === 0) {
		segments.push('index.md');
	} else {
		const last = segments.at(-1);
		if (last) {
			segments[segments.length - 1] = `${last}.md`;
		}
	}

	return `/${[locale, ...docsRoute.split('/'), ...segments].filter(Boolean).join('/')}`;
}

export function decodeMarkdownUrl(segments: string[]) {
	if (segments.length === 0) return [];

	const out = [...segments];
	const last = out.at(-1);
	if (last) {
		out[out.length - 1] = last.replace(/\.md$/, '');
	}
	if (out.length === 1 && out[0] === 'index') out.pop();
	return out;
}
