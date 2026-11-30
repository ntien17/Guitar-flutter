import type { Request, Response, RequestHandler } from 'express';
import type { SupabaseClients } from '../lib/supabase.js';
import { ApiError } from '../lib/api-error.js';
import { LessonService } from '../services/lesson.service.js';
import { MediaService } from '../services/media.service.js';
import { Stage3Gate } from '../services/stage3-gate.service.js';
import { stage3Error } from '../lib/stage3-error.js';
import type { LessonInput, LessonPatch, PageInput } from '../modules/lessons/lesson.schemas.js';

export function learningController(clients: SupabaseClients, gate: Stage3Gate) {
  const lessons = new LessonService();
  const media = new MediaService();
  const context = (req: Request) => {
    if (!req.auth || !req.userSupabase)
      throw new ApiError(401, 'UNAUTHENTICATED', 'Authentication is required.');
    return { actor: req.auth, client: req.userSupabase };
  };
  const privileged = async (req: Request) => {
    gate.writable();
    const { actor } = context(req);
    const client = clients.forAdmin(actor);
    await gate.verifyWriteSchema(client);
    return client;
  };
  const input = (res: Response) =>
    res.locals.validated as { body: LessonInput; params: { id: string }; query: PageInput };
  const list =
    (admin: boolean): RequestHandler =>
    async (req, res) => {
      res.json(await lessons.list(context(req).client, input(res).query, admin));
    };
  const detail =
    (admin: boolean): RequestHandler =>
    async (req, res) => {
      const { actor, client } = context(req);
      // Row authorization remains user-context RLS. Only then does the service
      // read the private content column and redact quiz answer keys for Users.
      let protectedClient;
      try { protectedClient = clients.forSystem(actor); }
      catch (error) {
        if (!(error instanceof ApiError) || error.code !== 'ADMIN_CLIENT_NOT_CONFIGURED') throw error;
        // Preserve pre-existing read-only installations: public Markdown is
        // still authorized by RLS; private documents are never read here.
      }
      res.json({ data: await lessons.get(client, input(res).params.id, admin, protectedClient) });
    };
  const create: RequestHandler = async (req, res) => {
    res.status(201).json({ data: await lessons.create(await privileged(req), input(res).body) });
  };
  const patch: RequestHandler = async (req, res) => {
    res.json({
      data: await lessons.patch(
        await privileged(req),
        input(res).params.id,
        input(res).body as LessonPatch,
      ),
    });
  };
  const archive: RequestHandler = async (req, res) => {
    res.json({
      data: await lessons.archive(await privileged(req), input(res).params.id),
    });
  };
  const publish: RequestHandler = async (req, res) => {
    res.json({ data: await lessons.publish(await privileged(req), input(res).params.id) });
  };
  const restore: RequestHandler = async (req, res) => {
    res.json({ data: await lessons.restore(await privileged(req), input(res).params.id) });
  };
  const mediaList: RequestHandler = async (req, res) => {
    res.json(await media.list(context(req).client, input(res).query));
  };
  const mediaUpload: RequestHandler = async (req, res) => {
    const { actor } = context(req);
    if (!req.file) throw new ApiError(422, 'INVALID_UPLOAD', 'An image file is required.');
    res
      .status(201)
      .json({ data: await media.upload(await privileged(req), actor.user.id, req.file) });
  };
  const mediaDelete: RequestHandler = async (req, res) => {
    await media.remove(await privileged(req), input(res).params.id);
    res.status(204).end();
  };
  const mediaContent: RequestHandler = async (req, res) => {
    const { actor, client } = context(req);
    const result = await media.download(
      client,
      input(res).params.id,
      actor.access.role === 'admin',
    );
    res.set('Content-Security-Policy', "default-src 'none'; sandbox");
    res.type(result.mime).send(result.data);
  };
  const dashboard: RequestHandler = async (req, res) => {
    const client = context(req).client;
    const statuses = ['draft', 'published', 'archived'] as const;
    const counts = await Promise.all(
      statuses.map(async (status) => {
        const result = await client
          .from('lessons')
          .select('id', { count: 'exact', head: true })
          .eq('status', status);
        if (result.error) throw stage3Error(result.error);
        return [status, result.count ?? 0];
      }),
    );
    let writesEnabled = true;
    try {
      gate.writable();
    } catch {
      writesEnabled = false;
    }
    res.json({ data: { lessons: Object.fromEntries(counts), writes_enabled: writesEnabled } });
  };
  return {
    list,
    detail,
    create,
    patch,
    archive,
    publish,
    restore,
    mediaList,
    mediaUpload,
    mediaDelete,
    mediaContent,
    dashboard,
  };
}
