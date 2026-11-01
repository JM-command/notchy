import { useEffect, useRef, useState } from 'react';

export function Shot({
	src,
	alt,
	width,
	height,
	label,
	priority = false,
}: {
	src: string;
	alt: string;
	width: number;
	height: number;
	label: string;
	priority?: boolean;
}) {
	const ref = useRef<HTMLImageElement>(null);
	const [missing, setMissing] = useState(false);

	useEffect(() => {
		const img = ref.current;
		if (img && img.complete && img.naturalWidth === 0) setMissing(true);
	}, []);

	return (
		<div
			className={`shot${missing ? ' is-missing' : ''}`}
			style={{ aspectRatio: `${width} / ${height}` }}
		>
			{missing ? (
				<span className="shot-empty">
					<b>{label}</b>
					Capture à venir
				</span>
			) : (
				<img
					ref={ref}
					src={src}
					alt={alt}
					width={width}
					height={height}
					loading={priority ? 'eager' : 'lazy'}
					fetchPriority={priority ? 'high' : undefined}
					onError={() => setMissing(true)}
				/>
			)}
		</div>
	);
}
