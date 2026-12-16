// The end-to-end run ends with no process of its own left running on the machine that ran it. Convex's local backend
// starts a Node process to run "use node" actions, with a temp folder of its own; a backend ended with SIGTERM left
// that process running under init, one per test file, holding its folder, until the machine restarted.
import { execFileSync } from "node:child_process";
import { existsSync } from "node:fs";
import { connect } from "node:net";
import { afterAll, beforeAll, expect, test } from "vitest";
import { deployFunctions, type LocalBackend, startClerkIssuer, startConvexBackend } from "./support/stack";

let clerk: Awaited<ReturnType<typeof startClerkIssuer>>;
const started: LocalBackend[] = [];

beforeAll(async () => {
  clerk = await startClerkIssuer();
});

// Stops a backend a failed test left running; stopping one already stopped does nothing.
afterAll(async () => {
  await Promise.all(started.map((backend) => backend.stop()));
  await clerk?.close();
});

// The Node action executors a backend process started, as `ps` lists them on macOS and Linux:
// `node <folder>/local.cjs --ipc-path <folder>/.executor.sock --tempdir <folder>`.
function executorsOf(backendPid: number) {
  const rows = execFileSync("ps", ["-A", "-o", "pid=,ppid=,command="]).toString().split("\n");
  return rows.flatMap((row) => {
    const match = row.trim().match(/^(\d+)\s+(\d+)\s+node .*\/local\.cjs --ipc-path .* --tempdir (.+)$/);
    return match && Number(match[2]) === backendPid ? [{ pid: Number(match[1]), folder: match[3] }] : [];
  });
}

function running(pid: number) {
  try {
    process.kill(pid, 0);
    return true;
  } catch {
    return false;
  }
}

// An executor the backend killed as it stopped can outlive it by the moment init takes to reap it.
async function stillRunningAfterReaping(pids: number[]) {
  for (let attempt = 0; attempt < 50 && pids.some(running); attempt += 1) await new Promise((r) => setTimeout(r, 100));
  return pids.filter(running);
}

async function deployedBackend() {
  const backend = await startConvexBackend();
  started.push(backend);
  deployFunctions(backend, { CLERK_JWT_ISSUER_DOMAIN: clerk.issuer });
  const executors = executorsOf(backend.process.pid!);
  expect(executors).toHaveLength(1);
  expect(executors.filter((executor) => existsSync(executor.folder))).toEqual(executors);
  return { backend, executors };
}

async function expectNothingLeft(executors: { pid: number; folder: string }[]) {
  expect(await stillRunningAfterReaping(executors.map((executor) => executor.pid))).toEqual([]);
  expect(executors.filter((executor) => existsSync(executor.folder))).toEqual([]);
}

test("stopping the backend stops the Node action executor it started and removes its temp folder", async () => {
  const { backend, executors } = await deployedBackend();

  await backend.stop();

  await expectNothingLeft(executors);
});

// A test that times out can leave its request open, and the backend's shutdown waits for open requests to end.
test("stopping the backend while a request is still open stops its executor too", async () => {
  const { backend, executors } = await deployedBackend();
  const request = connect(Number(new URL(backend.url).port), "127.0.0.1");
  // The backend may reset the connection as it stops.
  request.on("error", () => {});
  await new Promise((r) => request.once("connect", r));
  request.write("POST /api/action HTTP/1.1\r\nHost: 127.0.0.1\r\nContent-Type: application/json\r\nContent-Length: 100\r\n\r\n{");

  try {
    await backend.stop();
  } finally {
    request.destroy();
  }

  await expectNothingLeft(executors);
});
