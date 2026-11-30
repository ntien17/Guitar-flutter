import type { Request, Response, RequestHandler } from 'express';
import type { SupabaseClients } from '../lib/supabase.js';
import type { Stage3Gate } from '../services/stage3-gate.service.js';
import { LibraryService } from '../services/library.service.js';
import { songInput } from '../modules/library/library.schemas.js';
import {ChordReviewService,reviewValidation} from '../services/chord-review.service.js';

export function libraryController(clients:SupabaseClients,gate:Stage3Gate){
  const service=new LibraryService();
  // Lazy-load the local queue only when the Admin review screen is requested.
  let reviews:ChordReviewService|undefined;
  const reviewService=()=>reviews??=new ChordReviewService();
  const run=(fn:(c:any,v:any)=>Promise<any>,admin=false,write=false,paged=false):RequestHandler=>async(req:Request,res:Response)=>{
    gate.read();if(write)gate.mvpWrite();
    const c=admin?clients.forAdmin(req.auth!):req.userSupabase!;
    const result=await fn(c,res.locals.validated);res.json(paged?result:{data:result});
  };
  return {
    reviewQueue:run(c=>{gate.chordReviewDevelopment();return reviewService().queue(c);},true),
    reviewValidate:run(async(_c,v)=>{gate.chordReviewDevelopment();return reviewValidation(v.body.name,v.body.payload);},true),
    reviewAction:(async(req:Request,res:Response)=>{gate.chordReviewDevelopment();gate.read();gate.mvpWrite();const v=res.locals.validated;res.json({data:await reviewService().action(clients.forAdmin(req.auth!),req.auth!.user.id,v.params.id,v.body)});}) as RequestHandler,
    chords:(admin=false)=>run((c,v)=>service.chords(c,v.query,admin),admin),
    chord:(admin=false)=>run((c,v)=>service.chord(c,v.params.id,admin),admin),
    saveChord:run((c,v)=>service.saveChord(c,v.body,v.params.id),true,true),
    saveVoicing:(async(req:Request,res:Response)=>{
      gate.read();gate.mvpWrite();
      const v=res.locals.validated;const c=clients.forAdmin(req.auth!);
      const {publish,...payload}=v.body;
      const saved=await service.saveVoicing(c,v.params.id,publish?{...payload,is_default:false}:payload,v.params.voicingId);
      if(publish&&!v.params.voicingId){
        gate.chordReviewDevelopment();
        const actor=req.auth!.user.id,note='Đã kiểm tra và xuất bản bởi Admin.';
        const approved=await reviewService().action(c,actor,saved.id,{action:'approve',version:0,human_review:note,human_confirmed:true,set_default:payload.is_default===true});
        await reviewService().action(c,actor,saved.id,{action:'publish',version:approved.version,human_review:note,human_confirmed:true,set_default:payload.is_default===true});
        res.json({data:{...saved,is_published:true,is_default:payload.is_default===true}});
        return;
      }
      res.json({data:saved});
    }) as RequestHandler,
    deleteVoicing:run((c,v)=>service.deleteVoicing(c,v.params.id,v.params.voicingId),true,true),
    songs:(admin=false)=>run((c,v)=>service.songs(c,v.query,admin),admin,false,true),
    song:(admin=false)=>run((c,v)=>service.song(c,v.params.id,admin),admin),
    saveSong:run((c,v)=>service.saveSong(c,v.body,v.params.id),true,true),
    publish:run(async(c,v)=>{const row=await service.song(c,v.params.id,true);return service.saveSong(c,songInput.parse(Object.fromEntries(Object.keys(songInput.shape).map(k=>[k,row[k]]))),v.params.id,true);},true,true),
    archive:run((c,v)=>service.status(c,v.params.id,'archived'),true,true),
    restore:run((c,v)=>service.status(c,v.params.id,'draft'),true,true),
    taxonomy:(table:'genres'|'rhythms',admin=false)=>run(c=>service.taxonomy(c,table,admin),admin),
    saveTaxonomy:(table:'genres'|'rhythms')=>run((c,v)=>service.saveTaxonomy(c,table,v.body,v.params.id),true,true),
  };
}
