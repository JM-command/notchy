export type DocsSearchEntry = {
	url: string;
	title: string;
	description: string;
	folder: string;
};

export type DocsNavLink = {
	title: string;
	href: string;
};

export type DocsNavFolder = {
	name: string;
	items: readonly DocsNavLink[];
};

export const docsTopLevel = [
	{ name: 'Introduction', href: '/docs' },
	{ name: 'Premiers pas', href: '/docs/premiers-pas' },
	{ name: 'Installation', href: '/docs/installation' },
] as const satisfies readonly { name: string; href: string }[];

export const docsFolders = [
	{
		name: 'Utilisation',
		items: [
			{ title: 'Modules', href: '/docs/modules' },
			{ title: 'Raccourcis', href: '/docs/raccourcis' },
		],
	},
	{
		name: 'Aide',
		items: [
			{ title: 'Confidentialité', href: '/docs/confidentialite' },
			{ title: 'Permission écran', href: '/docs/depannage-permission-ecran' },
		],
	},
] as const satisfies readonly DocsNavFolder[];

export const docsSearchIndex = [
	{
		url: '/docs',
		title: 'Documentation',
		description: 'Notchy, une app Mac dans la notch, et ce qu\'elle fait.',
		folder: '',
	},
	{
		url: '/docs/premiers-pas',
		title: 'Premiers pas',
		description: 'Premier lancement et permissions à accorder.',
		folder: '',
	},
	{
		url: '/docs/installation',
		title: 'Installation',
		description: 'Installer Notchy sur un Mac avec encoche.',
		folder: '',
	},
	{
		url: '/docs/modules',
		title: 'Modules',
		description: 'Sessions, quotas, Dépôt, capture, enregistreur, outils d\'écran, chat.',
		folder: 'Utilisation',
	},
	{
		url: '/docs/raccourcis',
		title: 'Raccourcis',
		description: 'Les raccourcis globaux en Option + lettre.',
		folder: 'Utilisation',
	},
	{
		url: '/docs/confidentialite',
		title: 'Confidentialité',
		description: 'Ce que Notchy lit, ce qu\'il écrit, ce qui sort de ton Mac.',
		folder: 'Aide',
	},
	{
		url: '/docs/depannage-permission-ecran',
		title: 'Permission écran',
		description: 'Réparer l\'enregistrement d\'écran qui échoue.',
		folder: 'Aide',
	},
] as const satisfies readonly DocsSearchEntry[];

export const docsPageOrder: readonly DocsNavLink[] = docsSearchIndex.map((page) => ({
	title: page.title,
	href: page.url,
}));

export function docsSplat(href: string) {
	return href === '/docs' ? '' : href.replace(/^\/docs\//, '');
}

export function getDocsNeighbours(href: string) {
	const index = docsPageOrder.findIndex((page) => page.href === href);
	if (index < 0) return { previous: null, next: null };

	return {
		previous: index > 0 ? docsPageOrder[index - 1] : null,
		next: index < docsPageOrder.length - 1 ? docsPageOrder[index + 1] : null,
	};
}

export function isDocsHrefActive(href: string, pathname: string) {
	if (href === '/docs') return pathname === '/docs' || pathname === '/docs/';
	return pathname === href || pathname.startsWith(`${href}/`);
}
