// The few parts of Cloudflare's runtime this Worker uses. `@cloudflare/workers-types` redeclares the web's own types,
// which the tests in the same TypeScript project take from the DOM library.
declare module "cloudflare:workers" {
  export abstract class DurableObject<Env = unknown> {
    constructor(ctx: DurableObjectState, env: Env);
    protected ctx: DurableObjectState;
    protected env: Env;
    alarm?(): Promise<void>;
  }
}

interface DurableObjectState {
  storage: {
    get<T>(key: string): Promise<T | undefined>;
    put<T>(key: string, value: T): Promise<void>;
    setAlarm(at: number): Promise<void>;
    deleteAll(): Promise<void>;
  };
}

interface DurableObjectNamespace<T> {
  getByName(name: string): T;
}

interface ForwardableEmailMessage {
  readonly from: string;
  readonly to: string;
  readonly headers: Headers;
  setReject(reason: string): void;
}
