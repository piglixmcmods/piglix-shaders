import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { DatabaseSync, type SQLInputValue } from 'node:sqlite';

const __dirname = dirname(fileURLToPath(import.meta.url));

/**
 * Real SQLite-backed Cloudflare D1 test implementation using Node's built-in `node:sqlite`.
 * Executes real SQL migrations (`0001` + `0002`), CHECK/UNIQUE/FOREIGN KEY constraints,
 * and genuine atomic `BEGIN IMMEDIATE` ... `COMMIT` / `ROLLBACK` semantics for `db.batch()`.
 */
export class SqliteD1Database implements D1Database {
  readonly sqlite: DatabaseSync;

  constructor(applyMigrations = true) {
    this.sqlite = new DatabaseSync(':memory:');
    this.sqlite.exec('PRAGMA foreign_keys = ON;');
    if (applyMigrations) {
      const m1 = readFileSync(join(__dirname, '../migrations/0001_ai_shader_studio.sql'), 'utf8');
      const m2 = readFileSync(join(__dirname, '../migrations/0002_harden_leases_and_quota.sql'), 'utf8');
      const m3 = readFileSync(join(__dirname, '../migrations/0003_failure_logs_and_feedback.sql'), 'utf8');
      this.sqlite.exec(m1);
      this.sqlite.exec(m2);
      this.sqlite.exec(m3);
    }
  }

  prepare(query: string): D1PreparedStatement {
    return new SqlitePreparedStatement(this, query, []);
  }

  async batch<T = unknown>(statements: D1PreparedStatement[]): Promise<D1Result<T>[]> {
    this.sqlite.exec('BEGIN IMMEDIATE;');
    try {
      const results: D1Result<T>[] = [];
      for (const s of statements) {
        results.push(await (s as SqlitePreparedStatement).executeSync<T>());
      }
      this.sqlite.exec('COMMIT;');
      return results;
    } catch (err) {
      this.sqlite.exec('ROLLBACK;');
      throw err;
    }
  }

  async exec(query: string): Promise<D1ExecResult> {
    this.sqlite.exec(query);
    return { count: 1, duration: 0 };
  }

  async dump(): Promise<ArrayBuffer> {
    return new ArrayBuffer(0);
  }

  withSession(_constraintOrBookmark?: string): D1DatabaseSession {
    throw new Error('withSession not supported in SqliteD1Database');
  }
}

class SqlitePreparedStatement implements D1PreparedStatement {
  constructor(
    private readonly db: SqliteD1Database,
    private readonly sql: string,
    private readonly args: unknown[],
  ) {}

  bind(...values: unknown[]): D1PreparedStatement {
    return new SqlitePreparedStatement(this.db, this.sql, values);
  }

  private normalizedArgs(): SQLInputValue[] {
    return this.args.map((v) => (v === undefined ? null : (v as SQLInputValue)));
  }

  executeSync<T>(): D1Result<T> {
    const stmt = this.db.sqlite.prepare(this.sql);
    const params = this.normalizedArgs();
    const trimmed = this.sql.trim().toUpperCase();
    const returnsRows =
      trimmed.startsWith('SELECT') ||
      trimmed.startsWith('PRAGMA') ||
      /\bRETURNING\b/i.test(this.sql);

    if (returnsRows) {
      const rows = stmt.all(...params) as T[];
      return {
        results: rows,
        success: true,
        meta: {
          duration: 0.5,
          size_after: 0,
          rows_read: rows.length,
          rows_written: 0,
          last_row_id: 0,
          changed_db: false,
          changes: 0,
        },
      };
    }

    const res = stmt.run(...params);
    return {
      results: [] as T[],
      success: true,
      meta: {
        duration: 0.5,
        size_after: 0,
        rows_read: 0,
        rows_written: Number(res.changes),
        last_row_id: Number(res.lastInsertRowid),
        changed_db: Number(res.changes) > 0,
        changes: Number(res.changes),
      },
    };
  }

  async first<T = unknown>(colName?: string): Promise<T | null> {
    const res = this.executeSync<Record<string, unknown>>();
    const row = res.results?.[0] ?? null;
    if (!row) return null;
    if (colName) return (row[colName] as T) ?? null;
    return row as unknown as T;
  }

  async run<T = unknown>(): Promise<D1Result<T>> {
    return this.executeSync<T>();
  }

  async all<T = unknown>(): Promise<D1Result<T>> {
    return this.executeSync<T>();
  }

  raw<T = unknown[]>(options: { columnNames: true }): Promise<[string[], ...T[]]>;
  raw<T = unknown[]>(options?: { columnNames?: false }): Promise<T[]>;
  async raw<T = unknown[]>(options?: {
    columnNames?: boolean;
  }): Promise<T[] | [string[], ...T[]]> {
    const res = this.executeSync<Record<string, unknown>>();
    const rows = (res.results ?? []).map((r) => Object.values(r) as unknown as T);
    if (options?.columnNames && res.results?.[0]) {
      return [Object.keys(res.results[0]), ...rows] as [string[], ...T[]];
    }
    return rows;
  }
}
