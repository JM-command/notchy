import { releasesUrl } from '@/lib/shared.ts';
import { createFileRoute } from '@tanstack/react-router';

export const Route = createFileRoute('/download')({
	server: {
		handlers: {
			GET: () =>
				new Response(null, {
					status: 302,
					headers: { Location: releasesUrl, 'Cache-Control': 'no-store' },
				}),
		},
	},
});
