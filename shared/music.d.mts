export const sharpNotes: string[];
export const flatNotes: string[];
export const chordQualities: Record<string, number[]>;
export interface ChordIdentity {name:string;root:number;quality:string;bass:number|null;notes:string[];pitchClasses:number[];key:string}
export interface Barre {fret:number;from_string:number;to_string:number;finger:number}
export interface Voicing {frets?:number[];positions?:number[];fingers:number[];base_fret:number;barres?:Barre[]}
export function parseChord(value:string):ChordIdentity|null;
export function transposeChord(name:string,semitones:number,preferFlats?:boolean):string;
export function normalizeSearch(value:string):string;
export function inferBarres(frets:number[],fingers:number[]):Barre[];
export function validateVoicing(name:string,voicing:Voicing):{valid:boolean;errors:string[];notes:string[]};
export interface SongToken {type:'text'|'chord';value:string;offset:number}
export interface SongDocument {lines:{kind:'line'|'section';tokens:SongToken[];ending:string}[];chords:string[];errors:{line:number;column:number;offset:number;value:string}[]}
export function parseSong(source:string):SongDocument;
