import type { SupabaseClient } from "@supabase/supabase-js";
import type { AppConfig } from "../config/env.js";
import { ApiError } from "../lib/api-error.js";
import {
  lessonColumns,
  mediaColumns,
} from "../modules/lessons/lesson.schemas.js";

export class Stage3Gate {
  constructor(private readonly config: AppConfig) {}
  read(): void {
    if (!this.config.stage3ReadEnabled)
      throw new ApiError(
        503,
        "STAGE3_DISABLED",
        "Learning features are awaiting Development approval.",
      );
  }
  chordReviewDevelopment(): void {
    if(this.config.nodeEnv==='production'||(this.config.nodeEnv!=='test'&&new URL(this.config.supabaseUrl).hostname!=='tegpwgotenoqisbwigqv.supabase.co'))
      throw new ApiError(503,'CHORD_REVIEW_ENVIRONMENT','Chord review is restricted to the approved Development project.');
  }
  writable(): void {
    this.read();
    if (!this.config.stage3WriteEnabled || !this.config.stage3SchemaApproved) {
      throw new ApiError(
        503,
        "STAGE3_WRITES_DISABLED",
        "Learning changes are awaiting schema and permission approval.",
      );
    }
  }
  mvpWrite(): void {
    this.writable();
    if (!this.config.mvpSchemaApproved)
      throw new ApiError(
        503,
        "MVP_SCHEMA_UNAVAILABLE",
        "MVP schema is awaiting Development approval.",
      );
  }
  async verifyWriteSchema(client: SupabaseClient): Promise<void> {
    this.writable();
    // Read-only shape probes, never schema creation or automatic repair. No cache
    // of approval: mutations fail closed if a required relation/column disappears.
    const results = await Promise.all([
      client.from("lessons").select(lessonColumns).limit(0),
      client.from("media_assets").select(mediaColumns).limit(0),
      client.from("user_access").select("user_id,role,status").limit(0),
    ]);
    if (results.some((result) => result.error))
      throw new ApiError(
        503,
        "STAGE3_SCHEMA_UNAVAILABLE",
        "Approved learning schema is unavailable.",
      );
  }
}
