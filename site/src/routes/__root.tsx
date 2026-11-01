import {
	HeadContent,
	Outlet,
	Scripts,
	createRootRoute,
} from '@tanstack/react-router';
import { RootProvider } from 'fumadocs-ui/provider/tanstack';
import appCss from '../styles/app.css?url';
import landingCss from '../styles/landing.css?url';
import { siteUrl } from '../lib/shared.ts';

const title = 'Notchy, ton Mac dans la notch';
const description =
	'Une app Mac open source qui vit dans la notch : sessions Claude Code et Codex, quotas, dépôt de fichiers, capture, enregistreur, outils d\'écran et chat CPU.';

export const Route = createRootRoute({
	head: () => ({
		meta: [
			{ charSet: 'utf-8' },
			{ name: 'viewport', content: 'width=device-width, initial-scale=1' },
			{ title },
			{ name: 'description', content: description },
			{ name: 'theme-color', content: '#08090a' },
			{ property: 'og:type', content: 'website' },
			{ property: 'og:site_name', content: 'Notchy' },
			{ property: 'og:title', content: title },
			{ property: 'og:description', content: description },
			{ property: 'og:url', content: siteUrl },
			{ property: 'og:image', content: `${siteUrl}/product/notch-closed.png` },
			{ name: 'twitter:card', content: 'summary_large_image' },
		],
		links: [
			{ rel: 'stylesheet', href: appCss },
			{ rel: 'stylesheet', href: landingCss },
			{ rel: 'icon', href: '/favicon.svg', type: 'image/svg+xml' },
			{ rel: 'canonical', href: siteUrl },
		],
	}),
	component: RootLayout,
});

function RootLayout() {
	return (
		<html lang="fr" className="dark" suppressHydrationWarning>
			<head>
				<HeadContent />
			</head>
			<body className="flex min-h-screen flex-col">
				<a className="skip-link" href="#main-content">
					Aller au contenu
				</a>
				<RootProvider
					theme={{ defaultTheme: 'dark', enabled: false }}
					search={{ enabled: false }}
				>
					<Outlet />
				</RootProvider>
				<Scripts />
			</body>
		</html>
	);
}
