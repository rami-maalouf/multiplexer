import { createServer } from 'node:net';
import { join } from 'node:path';

// only a fresh loopback homeserver. the test never accepts a server, password or token.
export class Fixture {
  private server?: ReturnType<typeof Bun.spawn>;
  private readonly password = crypto.randomUUID().replaceAll('-', '');
  private base = '';
  private room = '';
  private peer = '';
  private owner = '';

  constructor(private directory: string) {}

  async boot() {
    const socket = createServer();
    await new Promise<void>((resolve, reject) => socket.once('error', reject).listen(0, '127.0.0.1', resolve));
    const address = socket.address();
    if (!address || typeof address === 'string') throw Error('no loopback port');
    await new Promise<void>(resolve => socket.close(() => resolve()));
    const host = '127.0.0.1:' + address.port;
    this.base = 'http://' + host;
    const config = {
      server_name: host,
      public_baseurl: this.base + '/',
      listeners: [{ port: address.port, tls: false, type: 'http', bind_addresses: ['127.0.0.1'],
        resources: [{ names: ['client'] }] }],
      database: { name: 'sqlite3', args: { database: 'test.db' } },
      report_stats: false,
      enable_registration: true,
      enable_registration_without_verification: true,
      federation_domain_whitelist: [],
      trusted_key_servers: [],
      suppress_key_server_warning: true,
      macaroon_secret_key: crypto.randomUUID(),
      max_event_delay_duration: '7d',
      rc_message: { per_second: 50, burst_count: 100 },
    };
    await Bun.write(join(this.directory, 'test.yaml'), JSON.stringify(config));
    await this.start();
    const register = (username: string) => this.api('register', '', {
      username, password: this.password, auth: { type: 'm.login.dummy' },
    });
    const a = await register('test1');
    const b = await register('test2');
    this.owner = a.access_token;
    this.peer = b.access_token;
    const room = await this.api('createRoom', this.peer, {
      name: 'Ferry plans', preset: 'private_chat', invite: [a.user_id],
    });
    this.room = 'rooms/' + encodeURIComponent(room.room_id);
    await this.api(this.room + '/join', this.owner, {});
    for (let i = 1; i <= 52; i++) await this.send('Island trip note ' + i);
  }

  async start() {
    this.server = Bun.spawn(['uv', 'run', '--no-project', '--python', '3.12', '--with', 'matrix-synapse==1.143.0',
      '--with', 'prometheus-client==0.21.1', '-m', 'synapse.app.homeserver', '-c', 'test.yaml'], {
      cwd: this.directory, stdout: 'ignore', stderr: Bun.file(join(this.directory, 'homeserver.log')),
      detached: true,
    });
    await waitFor('Synapse startup', async () => {
      if (this.server?.exitCode !== null) throw Error('local Synapse exited at startup');
      return await fetch(this.base + '/_matrix/client/versions', { redirect: 'error' }).then(r => r.ok, () => false);
    }, 120_000);
  }

  login(user: 'test1' | 'test2') {
    return { server: this.base, user, password: this.password };
  }

  async ownerID(): Promise<string> {
    const { user_id } = await this.api('account/whoami', this.owner);
    if (typeof user_id !== 'string' || !user_id.startsWith('@test1:')) throw Error('unexpected fixture owner');
    return user_id;
  }

  async send(body: string) {
    await this.api(this.room + '/send/m.room.message/' + crypto.randomUUID(), this.peer,
      { msgtype: 'm.text', body }, 'PUT');
  }

  async sendPhoto(png: Blob, caption: string) {
    const upload = await fetch(this.base + '/_matrix/media/v3/upload?filename=sample.png', {
      method: 'POST', redirect: 'error', signal: AbortSignal.timeout(10_000), body: png,
      headers: { 'Content-Type': 'image/png', Authorization: 'Bearer ' + this.peer },
    });
    if (!upload.ok) throw Error('loopback image upload failed with HTTP ' + upload.status);
    const { content_uri } = await upload.json();
    await this.api(this.room + '/send/m.room.message/' + crypto.randomUUID(), this.peer, {
      msgtype: 'm.image', filename: 'sample.png', body: caption, url: content_uri,
      info: { mimetype: 'image/png', size: png.size, w: 120, h: 120 },
    }, 'PUT');
  }

  async messages(encrypted = false) {
    const events = await this.api((encrypted ? this.encryptedRoom : this.room) + '/messages?dir=b&limit=20', this.peer);
    return events.chunk as {
      type: string,
      content: { body?: string, ciphertext?: string, algorithm?: string, msgtype?: string,
        filename?: string, url?: string, info?: { mimetype?: string, size?: number } }
    }[];
  }

  async attachment(uri: string) {
    const media = new URL(uri);
    if (media.protocol !== 'mxc:' || media.host !== new URL(this.base).host || !/^\/[\w-]+$/.test(media.pathname))
      throw Error('expected an upload on the disposable homeserver');
    const download = await fetch(this.base + '/_matrix/client/v1/media/download/' + media.host + media.pathname, {
      headers: { Authorization: 'Bearer ' + this.peer }, redirect: 'error', signal: AbortSignal.timeout(10_000),
    });
    if (!download.ok) throw Error('loopback media download failed with HTTP ' + download.status);
    return new Uint8Array(await download.arrayBuffer());
  }

  // reschedule an existing reminder from another session so the test needn't wait an hour.
  async moveReminder(seconds: number) {
    const path = 'user/' + encodeURIComponent(await this.ownerID()) + '/account_data/com.ramimaalouf.multiplexer.reminders';
    const state = await this.api(path, this.owner);
    const entry = state.reminders?.[decodeURIComponent(this.room.slice('rooms/'.length))];
    if (!entry?.set) throw Error('Mux did not save the reminder');
    entry.at = Date.now() + seconds * 1000;
    await this.api(path, this.owner, state, 'PUT');
    return entry.at as number;
  }

  private encryptedRoom = '';
  async encryptedChat() {
    const { room_id } = await this.api('createRoom', this.peer, {
      name: 'Private ferry notes', preset: 'private_chat', invite: [await this.ownerID()],
      initial_state: [{ type: 'm.room.encryption', state_key: '', content: { algorithm: 'm.megolm.v1.aes-sha2' } }],
    });
    this.encryptedRoom = 'rooms/' + encodeURIComponent(room_id);
    await this.api(this.encryptedRoom + '/join', this.owner, {});
  }

  async sessionCount() {
    const count = async (token: string) => (await this.api('devices', token)).devices.length;
    return await count(this.peer) + await count(this.owner);
  }

  private async api(path: string, token: string, data?: object, method?: string) {
    const response = await fetch(this.base + '/_matrix/client/v3/' + path, {
      method: method ?? (data ? 'POST' : 'GET'),
      headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: 'Bearer ' + token } : {}) },
      body: data ? JSON.stringify(data) : undefined, redirect: 'error', signal: AbortSignal.timeout(10_000),
    });
    if (!response.ok) throw Error('loopback Matrix request failed with HTTP ' + response.status);
    return response.json();
  }

  async stop() {
    const server = this.server;
    if (!server || server.exitCode !== null) return;
    // uv and its homeserver live in the same private process group.
    try { process.kill(-server.pid, 'SIGTERM'); } catch { server.kill('SIGTERM'); }
    await server.exited;
  }
}

export async function waitFor(label: string, check: () => Promise<boolean>, ms = 30_000) {
  const deadline = Date.now() + ms;
  do {
    if (await check()) return;
    await Bun.sleep(350);
  } while (Date.now() < deadline);
  throw Error('timed out waiting for ' + label);
}
