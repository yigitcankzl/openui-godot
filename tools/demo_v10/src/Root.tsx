import React from 'react';
import {Composition} from 'remotion';
import {Demo, XClip, DEMO_FRAMES, XCLIP_FRAMES, defaultMarks} from './Demo';

export const Root: React.FC = () => (
	<>
		<Composition id="demo" component={Demo} durationInFrames={DEMO_FRAMES} fps={30} width={1920} height={1080} defaultProps={{marks: defaultMarks}} />
		<Composition id="xclip" component={XClip} durationInFrames={XCLIP_FRAMES} fps={30} width={1920} height={1080} defaultProps={{marks: defaultMarks}} />
	</>
);
