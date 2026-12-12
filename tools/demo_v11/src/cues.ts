// Prints the music cues for the marks in a props.json: node cues.js public/props.json
import {readFileSync} from 'fs';
import {cues, defaultMarks} from './timeline';

const props = JSON.parse(readFileSync(process.argv[2], 'utf8'));
console.log(JSON.stringify(cues({...defaultMarks, ...props.marks}), null, 1));
