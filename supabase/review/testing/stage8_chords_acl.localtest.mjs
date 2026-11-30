import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const { PGlite } = createRequire(join(tmpdir(), 'guitar-stage3-pg17', 'package.json'))('@electric-sql/pglite');
const sql = readFileSync(new URL('../stage8_chords_acl.proposed.sql', import.meta.url), 'utf8');
const db = new PGlite();
try {
  const { rows: [cluster] } = await db.query("SELECT system_identifier::text AS id, current_setting('server_version_num')::int / 10000 AS major FROM pg_control_system()");
  assert.equal(cluster.major, 17);
  await db.exec(`CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
    CREATE TABLE chords(id int PRIMARY KEY); ALTER TABLE chords ENABLE ROW LEVEL SECURITY;
    GRANT ALL ON chords TO anon,authenticated,service_role;
    CREATE POLICY legacy_read ON chords FOR SELECT TO anon,authenticated USING(true);
    INSERT INTO chords VALUES(1)`);
  await assert.rejects(db.exec(sql), /Separate ACL approval required/);
  await db.exec('ROLLBACK');
  const testSql = sql.replace('boolean := false','boolean := true').replace('7692130048193495360',cluster.id);
  assert.match(testSql,/ROLLBACK;\s*$/);
  await db.exec(testSql.replace(/ROLLBACK;\s*$/,''));
  await db.exec('SET LOCAL ROLE authenticated');
  assert.deepEqual((await db.query('SELECT id FROM chords')).rows,[{id:1}]);
  await db.exec('RESET ROLE');
  assert.equal((await db.query("SELECT has_table_privilege('anon','chords','TRUNCATE') AS allowed")).rows[0].allowed,false);
  assert.equal((await db.query("SELECT has_table_privilege('service_role','chords','UPDATE') AS allowed")).rows[0].allowed,true);
  await db.exec('ROLLBACK');
  assert.equal((await db.query("SELECT has_table_privilege('anon','chords','TRUNCATE') AS allowed")).rows[0].allowed,true);
  await db.exec('CREATE ROLE inherited_writer; GRANT UPDATE(id) ON chords TO inherited_writer; GRANT inherited_writer TO authenticated');
  await assert.rejects(db.exec(testSql),/Unexpected effective chord privileges/);
  await db.exec('ROLLBACK');
  console.log('PASS PG17: closed gate, owner reads, client ACL, service writes, rollback, inherited column drift');
} finally {
  await db.close();
}
