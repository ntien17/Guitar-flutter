import { Router } from 'express';
import type { SupabaseClients } from '../../lib/supabase.js';
import type { Stage3Gate } from '../../services/stage3-gate.service.js';
import { requireAdmin } from '../../middleware/require-admin.js';
import { requireActiveUser } from '../../middleware/require-active-user.js';
import { validate } from '../../middleware/validate.js';
import { requestSchema,empty,idParams } from '../lessons/lesson.schemas.js';
import * as s from './library.schemas.js';
import { libraryController } from '../../controllers/library.controller.js';
export function libraryRoutes(clients:SupabaseClients,gate:Stage3Gate){
  const c=libraryController(clients,gate),chords=Router(),songs=Router(),taxonomy=Router(),admin=Router();
  chords.use(requireActiveUser);songs.use(requireActiveUser);taxonomy.use(requireActiveUser);
  chords.get('/',validate(requestSchema(empty,empty,s.chordsQuery)),c.chords());chords.get('/:id',validate(requestSchema(empty,idParams)),c.chord());
  songs.get('/',validate(requestSchema(empty,empty,s.songsQuery)),c.songs());songs.get('/:id',validate(requestSchema(empty,idParams)),c.song());
  admin.use((req,_res,next)=>/^\/(chords|songs|genres|rhythms)(\/|$)/.test(req.path)?next():next('router'),requireAdmin);
  admin.get('/chords/reviews',validate(requestSchema()),c.reviewQueue);
  admin.post('/chords/reviews/validate',validate(requestSchema(s.reviewValidate)),c.reviewValidate);
  admin.patch('/chords/reviews/:id',validate(requestSchema(s.reviewAction,idParams)),c.reviewAction);
  admin.get('/chords',validate(requestSchema(empty,empty,s.chordsQuery)),c.chords(true));admin.get('/chords/:id',validate(requestSchema(empty,idParams)),c.chord(true));
  admin.post('/chords',validate(requestSchema(s.chordInput)),c.saveChord);admin.patch('/chords/:id',validate(requestSchema(s.chordInput,idParams)),c.saveChord);
  admin.post('/chords/:id/voicings',validate(requestSchema(s.voicingSaveInput,idParams)),c.saveVoicing);
  admin.patch('/chords/:id/voicings/:voicingId',validate(requestSchema(s.voicingSaveInput,s.chordParams)),c.saveVoicing);
  admin.delete('/chords/:id/voicings/:voicingId',validate(requestSchema(empty,s.chordParams)),c.deleteVoicing);
  admin.get('/songs',validate(requestSchema(empty,empty,s.songsQuery)),c.songs(true));admin.get('/songs/:id',validate(requestSchema(empty,idParams)),c.song(true));
  admin.post('/songs',validate(requestSchema(s.songInput)),c.saveSong);admin.patch('/songs/:id',validate(requestSchema(s.songInput,idParams)),c.saveSong);
  admin.post('/songs/:id/publish',validate(requestSchema(s.publishInput,idParams)),c.publish);
  admin.post('/songs/:id/archive',validate(requestSchema(empty,idParams)),c.archive);admin.post('/songs/:id/restore',validate(requestSchema(empty,idParams)),c.restore);
  admin.delete('/songs/:id',validate(requestSchema(empty,idParams)),c.archive);
  for(const table of ['genres','rhythms'] as const){
    taxonomy.get(`/${table}`,validate(requestSchema()),c.taxonomy(table));
    admin.get(`/${table}`,validate(requestSchema()),c.taxonomy(table,true));
    admin.post(`/${table}`,validate(requestSchema(s.taxonomyInput)),c.saveTaxonomy(table));
    admin.patch(`/${table}/:id`,validate(requestSchema(s.taxonomyInput,idParams)),c.saveTaxonomy(table));
  }
  return {chords,songs,taxonomy,admin};
}
