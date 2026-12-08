// One mailbox per Mac: a Durable Object with its own SQLite storage.
// It holds the Mac's public key, a hash of the Mac's token, the names of connected AIs,
// and sealed notes until the Mac picks them up. It never sees a private key.
import { DurableObject } from "cloudflare:workers";

export const LIMITS = {
  pending: 200,              // notes waiting for pickup
  perDay: 300,               // saves a day
  keepDays: 30,              // notes not picked up are deleted after this
};

export type SaveResult = { ok: true } | { ok: false; error: string };

export class Mailbox extends DurableObject {
  sql: SqlStorage;

  constructor(ctx: DurableObjectState, env: unknown) {
    super(ctx, env as any);
    this.sql = ctx.storage.sql;
    this.tables();
  }

  private tables() {
    this.sql.exec(`CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT)`);
    this.sql.exec(`CREATE TABLE IF NOT EXISTS notes (id TEXT PRIMARY KEY, created INTEGER, box TEXT)`);
    this.sql.exec(`CREATE TABLE IF NOT EXISTS clients (name TEXT PRIMARY KEY, connected INTEGER)`);
  }

  private get(key: string): string | null {
    const rows = this.sql.exec(`SELECT value FROM meta WHERE key = ?`, key).toArray();
    return rows.length ? (rows[0].value as string) : null;
  }
  private set(key: string, value: string) {
    this.sql.exec(`INSERT OR REPLACE INTO meta (key, value) VALUES (?, ?)`, key, value);
  }

  async init(publicKey: string, tokenHash: string): Promise<boolean> {
    if (this.get("publicKey")) return false;   // ids are random; a clash means something is wrong
    this.set("publicKey", publicKey);
    this.set("tokenHash", tokenHash);
    this.set("created", String(Date.now()));
    return true;
  }

  async publicKey(): Promise<string | null> { return this.get("publicKey"); }

  async checkMac(tokenHash: string): Promise<boolean> {
    const h = this.get("tokenHash");
    return h !== null && h === tokenHash;
  }

  async addClient(name: string) {
    this.sql.exec(`INSERT OR REPLACE INTO clients (name, connected) VALUES (?, ?)`, name.slice(0, 80), Date.now());
  }

  async save(box: string, now = Date.now()): Promise<SaveResult> {
    if (!this.get("publicKey")) return { ok: false, error: "not_connected" };
    this.purge(now);
    const pending = this.sql.exec(`SELECT COUNT(*) AS n FROM notes`).one().n as number;
    if (pending >= LIMITS.pending) return { ok: false, error: "mailbox_full" };
    const day = new Date(now).toISOString().slice(0, 10);
    const used = this.get("day") === day ? Number(this.get("dayCount") ?? 0) : 0;
    if (used >= LIMITS.perDay) return { ok: false, error: "daily_limit" };
    this.set("day", day);
    this.set("dayCount", String(used + 1));
    const id = `${now.toString(36)}-${crypto.randomUUID().slice(0, 8)}`;
    this.sql.exec(`INSERT INTO notes (id, created, box) VALUES (?, ?, ?)`, id, now, box);
    return { ok: true };
  }

  async list(now = Date.now()) {
    this.purge(now);
    this.set("lastPickup", String(now));
    return this.sql.exec(`SELECT id, created, box FROM notes ORDER BY created LIMIT 50`).toArray()
      .map((r) => ({ id: r.id as string, created: r.created as number, box: r.box as string }));
  }

  async ack(ids: string[]) {
    for (const id of ids.slice(0, 100)) this.sql.exec(`DELETE FROM notes WHERE id = ?`, id);
  }

  async status() {
    return {
      pending: this.sql.exec(`SELECT COUNT(*) AS n FROM notes`).one().n as number,
      clients: this.sql.exec(`SELECT name, connected FROM clients ORDER BY connected`).toArray()
        .map((r) => ({ name: r.name as string, connected: r.connected as number })),
    };
  }

  /** Unpair: everything goes, so tokens pointing here stop working. */
  async wipe() { await this.ctx.storage.deleteAll(); this.tables(); }

  private purge(now: number) {
    this.sql.exec(`DELETE FROM notes WHERE created < ?`, now - LIMITS.keepDays * 86400_000);
  }
}
