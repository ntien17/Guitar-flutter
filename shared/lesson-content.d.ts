// Wire contract only: safe to import in clients; no server configuration/code.
export interface BlockBase<T extends string, D> { id: string; type: T; order: number; data: D }
export type TextBlock = BlockBase<'text', { title: string; text: string }>;
export type ImageBlock = BlockBase<'image', { media_id: string; alt: string; caption: string }>;
export type ChordBlock = BlockBase<'chord', { name: string; positions: number[]; fingers: number[]; base_fret: number; instructions: string }>;
export interface QuizData { question: string; options: { id: string; text: string }[]; correct_option_id: string; explanation: string }
export type QuizBlock = BlockBase<'quiz', QuizData>;
export type PracticeBlock = BlockBase<'practice', { title: string; duration_seconds: number; chords: string[]; target_changes: number; instructions: string }>;
export type ContentBlock = TextBlock | ImageBlock | ChordBlock | QuizBlock | PracticeBlock;
export interface LessonContent { version: 1; blocks: ContentBlock[] }
export type PublicContentBlock = Exclude<ContentBlock, QuizBlock> | BlockBase<'quiz', Omit<QuizData, 'correct_option_id' | 'explanation'>>;
export interface PublicLessonContent { version: 1; blocks: PublicContentBlock[] }
