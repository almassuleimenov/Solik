import { createServer, type Server } from "node:http";
import type { AddressInfo } from "node:net";
import { createClient } from "@libsql/client";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { databaseProblem } from "@/server/db";

describe("неверная настройка базы называется прямо", () => {
  let server: Server;
  let url: string;
  // Отвечает статусом, который передали вместо токена.
  beforeAll(async () => {
    server = createServer((q, r) => {
      r.statusCode = Number(q.headers.authorization?.split(" ")[1]);
      r.end("{}");
    });
    await new Promise<void>((done) => server.listen(0, "127.0.0.1", done));
    url = `http://127.0.0.1:${(server.address() as AddressInfo).port}`;
  });
  afterAll(() => server.close());

  const problem = async (address: string, authToken: string) => {
    try {
      await createClient({ url: address, authToken }).execute("SELECT 1");
    } catch (error) {
      return databaseProblem(error);
    }
  };

  it("токен, адрес и перенос строки в токене", async () => {
    expect(await problem(url, "401")).toContain("DATABASE_AUTH_TOKEN");
    expect(await problem(url, "404")).toContain("не найдена");
    expect(await problem("mybase", "x")).toContain("записан неверно");
    const broken = await problem(url, "secret\nvalue");
    expect(broken).toContain("DATABASE_AUTH_TOKEN");
    expect(broken).not.toContain("secret");
  });
  it("сбой сети и 500 не выдаются за ошибку настройки", async () => {
    expect(await problem(url, "500")).toBeNull();
    expect(await problem("http://127.0.0.1:1", "x")).toBeNull();
  });
});
