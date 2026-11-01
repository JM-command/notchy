import { GithubMark } from '@/components/logo.tsx';
import { Shot } from '@/components/shot.tsx';
import { githubUrl } from '@/lib/shared.ts';
import { createFileRoute, Link } from '@tanstack/react-router';
import { ArrowDown, ArrowUpRight, Check } from 'lucide-react';

export const Route = createFileRoute('/')({ component: LandingPage });

type Module = {
	id: string;
	number: string;
	title: string;
	lead: string;
	points: string[];
	note?: string;
	image: string;
	label: string;
	alt: string;
	width: number;
	height: number;
};

const modules: Module[] = [
	{
		id: 'sessions',
		number: '01 / Notch et sessions',
		title: 'Tes agents te préviennent. Tu réponds depuis la notch.',
		lead: 'Les sessions Claude Code et Codex actives sont listées dans la notch. Quand l’une attend une permission ou pose une question, la notch s’ouvre et clignote.',
		points: [
			'Approuver ou refuser une permission sans changer de fenêtre',
			'Répondre aux questions interactives de Claude, étape par étape',
			'Un clic sur une session ouvre le bon onglet de Terminal ou iTerm2',
		],
		note: 'Les hooks s’installent après aperçu et confirmation, avec une sauvegarde de tes fichiers.',
		image: '/product/sessions.png',
		label: 'Sessions',
		alt: 'Onglet Sessions de Notchy avec une permission Claude Code en attente',
		width: 1200,
		height: 800,
	},
	{
		id: 'quotas',
		number: '02 / Quotas',
		title: 'Ce qu’il te reste, d’un coup d’œil.',
		lead: 'Un anneau dans la notch fermée montre le quota restant de l’agent le plus bas. L’onglet Usage détaille Claude et Codex avec une courbe et une prévision au reset.',
		points: [
			'Claude : session de 5 heures et hebdomadaire',
			'Codex : fenêtre en cours et reset',
			'Vert, orange, rouge selon le quota restant',
		],
		note: 'Le calcul vient du CLI d’Agent Burn, embarqué dans l’app.',
		image: '/product/usage.png',
		label: 'Usage',
		alt: 'Onglet Usage de Notchy avec le quota restant de Claude et une courbe',
		width: 1200,
		height: 800,
	},
	{
		id: 'depot',
		number: '03 / Dépôt',
		title: 'Une étagère pour ce qui traîne.',
		lead: 'Glisse un fichier, une image ou un texte sur la notch. Notchy en garde une copie, tu la reprends où tu veux en la glissant dehors.',
		points: [
			'Copie, jamais déplacement : l’original reste intact',
			'Nettoyage automatique après 3, 7 ou 30 jours',
			'Annuler visible pendant 5 secondes après un retrait',
		],
		image: '/product/depot.png',
		label: 'Dépôt',
		alt: 'Onglet Dépôt de Notchy avec des fichiers déposés',
		width: 1200,
		height: 800,
	},
	{
		id: 'capture',
		number: '04 / Capture et enregistrement',
		title: 'Capturer, lire, enregistrer.',
		lead: 'Capture de zone, lecture du texte, capture défilante et masquage des données sensibles. L’enregistreur filme l’écran avec pause, bulle caméra et micro, puis peut sortir un GIF.',
		points: [
			'Capture de zone, OCR et capture défilante',
			'Masquer email, téléphone, IBAN et token',
			'MP4 avec micro ou son de l’ordinateur, GIF en un raccourci',
		],
		image: '/product/recorder.png',
		label: 'Enregistreur',
		alt: 'Onglet Enregistreur de Notchy avec le minuteur et la bulle caméra',
		width: 1200,
		height: 800,
	},
	{
		id: 'ecran',
		number: '05 / Outils d’écran',
		title: 'Montrer l’écran proprement.',
		lead: 'Spotlight du curseur, zoom, dessin et halo du curseur, tout au raccourci. Le mode enregistrement cache la notch et garde ces overlays pour tes vidéos.',
		points: [
			'Spotlight et zoom qui suivent la souris',
			'Dessin : ligne, ellipse, texte, gomme, tableau blanc',
			'Mode enregistrement : la notch disparaît, les overlays restent',
		],
		image: '/product/screen-tools.png',
		label: 'Outils d’écran',
		alt: 'Outils d’écran de Notchy : spotlight, zoom et dessin sur un écran',
		width: 1200,
		height: 800,
	},
	{
		id: 'chat',
		number: '06 / Chat et moniteur',
		title: 'Un chat qui court avec ton CPU.',
		lead: 'Dans la notch fermée, un chat anime la présence de l’app et accélère quand le processeur chauffe. L’onglet Chat ouvre le moniteur : CPU global et par cœur, mémoire, processus les plus gourmands.',
		points: [
			'Les relevés ne tournent que quand l’onglet est visible',
			'CPU de Notchy au repos sous 1 %',
		],
		image: '/product/chat.png',
		label: 'Chat',
		alt: 'Onglet Chat de Notchy avec le moniteur système',
		width: 1200,
		height: 800,
	},
];

const credits = [
	{
		name: 'Boring Notch',
		license: 'GPL-3.0',
		text: 'La base du fork : la notch, son animation et ses réglages. Les modules musique, calendrier, webcam et shelf ont été retirés.',
		href: 'https://github.com/TheBoredTeam/boring.notch',
	},
	{
		name: 'Ping Island',
		license: 'Apache 2.0',
		text: 'Base du module Sessions : suivi des sessions et validation des permissions depuis la notch.',
		href: 'https://github.com/erha19/ping-island',
	},
	{
		name: 'Agent Burn',
		license: 'MIT',
		text: 'Par Melvyn, basé sur ccusage. Le code de ce site et le CLI de quotas embarqué dans l’app viennent de là.',
		href: 'https://github.com/Melvynx/agent-burn',
	},
	{
		name: 'macshot',
		license: 'GPL-3.0',
		text: 'Référence de la capture d’écran, portée module par module.',
		href: 'https://github.com/sw33tLie/macshot',
	},
] as const;

const inspirations = ['RunCat', 'Presentify', 'CleanShot X', 'Tella'] as const;

function Download({ small = false }: { small?: boolean }) {
	return (
		<a className={`download${small ? ' small' : ''}`} href="/download">
			<ArrowDown size={17} />
			Télécharger pour Mac
		</a>
	);
}

function LandingPage() {
	return (
		<div className="landing">
			<header className="site-header">
				<a href="/" className="brand">
					<img src="/logo.svg" alt="" width="30" height="30" />
					Notchy
				</a>
				<nav aria-label="Navigation principale">
					<a href="#modules">Modules</a>
					<a href="#idees">L’idée</a>
					<Link to="/docs/$" params={{ _splat: '' }}>
						Docs
					</Link>
					<a href={githubUrl} aria-label="Notchy sur GitHub">
						<GithubMark size={20} />
					</a>
				</nav>
				<Download small />
			</header>
			<main id="main-content">
				<section className="hero">
					<span className="release-note">
						<span />
						Open source, GPL-3.0
					</span>
					<h1>
						Ton Mac,
						<br />
						dans la <span>notch.</span>
					</h1>
					<p className="hero-description">
						Sessions Claude Code et Codex, quotas, dépôt de fichiers, capture,
						<br className="desktop-break" /> enregistrement, outils d’écran et un chat.
						Une seule présence à l’écran.
					</p>
					<div className="hero-actions">
						<Download />
						<a className="secondary-link" href="#modules">
							Voir les modules
						</a>
					</div>
					<p className="compatibility">
						Gratuit et open source · macOS 14 ou plus · Apple Silicon
					</p>
					<div className="product-stage" id="app">
						<div className="stage-note">
							<span className="status-dot" />
							Sept modules, une seule icône : le chat dans la notch.
						</div>
						<Shot
							src="/product/notch-closed.png"
							alt="La notch de Notchy fermée, avec le chat à gauche et l’anneau de quota à droite"
							width={2120}
							height={900}
							label="Notch fermée"
							priority
						/>
						<div className="stage-caption">
							<span>Chat à gauche, anneau de quota à droite.</span>
						</div>
					</div>
				</section>

				<div id="modules" className="modules">
					{modules.map((m, i) => (
						<section
							key={m.id}
							id={m.id}
							className={`feature-split module${i % 2 ? ' flip' : ''}`}
						>
							<div className="feature-copy">
								<span className="section-number">{m.number}</span>
								<h2>{m.title}</h2>
								<p>{m.lead}</p>
								<ul>
									{m.points.map((p) => (
										<li key={p}>
											<Check />
											{p}
										</li>
									))}
								</ul>
								{m.note ? <p className="fine-print">{m.note}</p> : null}
							</div>
							<figure className="module-shot">
								<Shot
									src={m.image}
									alt={m.alt}
									width={m.width}
									height={m.height}
									label={m.label}
								/>
							</figure>
						</section>
					))}
				</div>

				<section className="idea-section" id="idees">
					<span className="section-number">Pourquoi 7 en 1</span>
					<h2>
						Une seule icône.
						<br />
						Pas sept apps.
					</h2>
					<div className="idea-grid">
						<div>
							<strong>Un seul endroit</strong>
							<p>
								Avant Notchy, il fallait une app pour la notch, une pour les
								sessions, une pour les quotas, une pour le chat, une pour les
								overlays. Ici, tout vit dans la notch, et chaque module se coupe
								dans les réglages.
							</p>
						</div>
						<div>
							<strong>Usage perso d’abord</strong>
							<p>
								Notchy est construit pour mon propre Mac, pour tourner des
								vidéos et travailler avec des agents. Ce n’est pas un produit
								poli pour tout le monde : c’est un outil qui sert d’abord à
								quelqu’un.
							</p>
						</div>
						<div>
							<strong>Ouvert quand même</strong>
							<p>
								Si ça peut t’être utile, le code est là. Tu peux le lire, le
								compiler, le modifier.
							</p>
						</div>
					</div>
				</section>

				<section className="open-section" id="open-source">
					<img src="/logo.svg" alt="Logo Notchy" width="88" height="88" loading="lazy" />
					<h2>Notchy est open source.</h2>
					<p>
						Licence GPL-3.0. Lis le code, compile-le,
						<br className="desktop-break" /> ou adapte-le à ton Mac.
					</p>
					<div className="hero-actions">
						<Download />
						<a className="secondary-link" href={githubUrl}>
							<GithubMark size={18} />
							JM-command/notchy
						</a>
					</div>
					<p className="compatibility">
						Signature ad hoc, non notarisée : premier lancement par clic droit, Ouvrir.
					</p>
				</section>

				<section className="credits" id="credits">
					<span className="section-number">Crédits</span>
					<h2>Construit sur le travail des autres.</h2>
					<p className="credits-lead">
						Notchy ne part pas de zéro. Voici ce qui en est la base, avec les
						licences. Les dépendances et textes complets sont dans le dépôt.
					</p>
					<div className="credits-grid">
						{credits.map((c) => (
							<a key={c.name} href={c.href} className="credit">
								<span className="credit-head">
									<strong>{c.name}</strong>
									<em>{c.license}</em>
								</span>
								<span>{c.text}</span>
								<ArrowUpRight size={14} />
							</a>
						))}
					</div>
					<p className="credits-note">
						<b>Inspirations de fonctionnalités :</b> {inspirations.join(', ')}. Ce sont des
						apps fermées. On a regardé ce qu’elles font et on l’a refait,
						aucun de leur code n’est copié.
					</p>
					<p className="credits-note">
						Des analyses techniques de référence ont été faites avec l’outil REA.
					</p>
				</section>

				<section className="faq">
					<h2>Quelques réponses.</h2>
					{[
						[
							'Comment l’installer ?',
							'Ouvre le DMG, glisse Notchy dans Applications, puis clic droit et Ouvrir au premier lancement : l’app n’est pas notarisée. Détails dans la documentation.',
						],
						[
							'Quelles permissions demande-t-il ?',
							'Enregistrement de l’écran pour la capture et l’enregistreur, et selon l’usage la caméra, le micro, l’automatisation de Terminal et l’accessibilité. Chacune n’est demandée que quand un module en a besoin.',
						],
						[
							'Est-ce que mes données sortent du Mac ?',
							'Non. Pas de compte, pas d’analytics. Seuls les appels que font déjà Claude et Codex pour lire tes quotas sortent. Détails dans la page Confidentialité.',
						],
						[
							'Je peux couper un module ?',
							'Oui, chaque module s’active ou se désactive dans les réglages, et la notch réagit tout de suite.',
						],
						[
							'Y a-t-il une version Windows ou Intel ?',
							'Non. Notchy est fait pour les Mac avec encoche, en Apple Silicon.',
						],
					].map(([question, answer]) => (
						<details key={question}>
							<summary>
								{question}
								<span>+</span>
							</summary>
							<p>{answer}</p>
						</details>
					))}
				</section>
			</main>
			<footer className="site-footer">
				<a className="brand" href="/">
					<img src="/logo.svg" alt="" width="26" height="26" />
					Notchy
				</a>
				<span>
					Par <a href="https://github.com/JM-command">Jaime</a>. Basé sur Boring Notch, Ping Island,
					Agent Burn et macshot.
				</span>
				<nav aria-label="Pied de page">
					<a href={githubUrl}>GitHub</a>
					<a href="/docs">Documentation</a>
					<a href="#credits">Crédits</a>
					<a href="/llms.txt">llms.txt</a>
					<a href={`${githubUrl}/blob/main/LICENSE`}>GPL-3.0</a>
				</nav>
			</footer>
		</div>
	);
}
