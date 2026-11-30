import { Router, type RequestHandler } from 'express';
import type { SupabaseClients } from '../../lib/supabase.js';
import type { Stage3Gate } from '../../services/stage3-gate.service.js';
import { requireActiveUser } from '../../middleware/require-active-user.js';
import { validate } from '../../middleware/validate.js';
import { requestSchema,empty } from '../lessons/lesson.schemas.js';
import * as s from './progress.schemas.js';
import { LearningProgressService } from '../../services/learning-progress.service.js';
import { ApiError } from '../../lib/api-error.js';
export function progressRoutes(clients:SupabaseClients, gate:Stage3Gate) {
  const router=Router(), service=new LearningProgressService();
  router.use(requireActiveUser);
  const run=(action:string, write=false):RequestHandler=>async(req,res)=>{
    if (!req.auth) throw new ApiError(401,'UNAUTHENTICATED','Sign in.');
    if(write) gate.mvpWrite(); else gate.read();
    const v=res.locals.validated;
    res.json({data:await service.call(clients.forSystem(req.auth),req.auth.user.id,action,
      {...v.query,...v.body,...(v.params.id ? {lesson_id:v.params.id}:{})})});
  };
  router.post('/clock',validate(requestSchema(s.clockInput)),run('clock',true));
  router.get('/lessons',validate(requestSchema(empty,empty,s.historyQuery)),run('lessons'));
  router.get('/lessons/:id',validate(requestSchema(empty,s.progressId)),run('lesson'));
  router.put('/lessons/:id',validate(requestSchema(s.blockProgress,s.progressId)),run('save_lesson',true));
  router.post('/practice-sessions',validate(requestSchema(s.practiceResult)),run('save_practice',true));
  router.get('/practice-sessions',validate(requestSchema(empty,empty,s.historyQuery)),run('practice'));
  router.get('/daily',validate(requestSchema(empty,empty,s.dailyQuery)),run('daily'));
  router.get('/summary',validate(requestSchema()),run('summary'));
  return router;
}
