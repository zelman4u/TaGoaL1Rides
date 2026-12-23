import type { Server as HttpServer } from 'node:http';
import { WebSocketServer, WebSocket } from 'ws';
import { verifyToken } from './auth';
import type { UserRole } from '../src/shared/types';

interface ClientMeta {
  ws: WebSocket;
  userId: string;
  role: UserRole;
}

export class RealtimeHub {
  private clients = new Set<ClientMeta>();
  private wss: WebSocketServer | null = null;

  attach(server: HttpServer) {
    this.wss = new WebSocketServer({ server, path: '/ws' });
    this.wss.on('connection', (ws, req) => {
      try {
        const url = new URL(req.url || '/ws', 'http://localhost');
        const token = url.searchParams.get('token');
        if (!token) {
          ws.close(4001, 'Missing authentication token');
          return;
        }
        const payload = verifyToken(token);
        if (!payload) {
          ws.close(4003, 'Invalid or expired token');
          return;
        }
        const client: ClientMeta = {
          ws,
          userId: payload.sub,
          role: payload.role,
        };
        this.clients.add(client);

        ws.send(
          JSON.stringify({
            type: 'connected',
            payload: { userId: payload.sub, role: payload.role, ts: new Date().toISOString() },
          }),
        );

        ws.on('close', () => {
          this.clients.delete(client);
        });
        ws.on('error', () => {
          this.clients.delete(client);
        });
      } catch {
        ws.close(4000, 'Connection error');
      }
    });
  }

  sendToUser(userId: string, type: string, payload: unknown) {
    const msg = JSON.stringify({ type, payload });
    for (const c of this.clients) {
      if (c.userId === userId && c.ws.readyState === WebSocket.OPEN) {
        c.ws.send(msg);
      }
    }
  }

  sendToRole(role: UserRole, type: string, payload: unknown) {
    const msg = JSON.stringify({ type, payload });
    for (const c of this.clients) {
      if (c.role === role && c.ws.readyState === WebSocket.OPEN) {
        c.ws.send(msg);
      }
    }
  }

  broadcastAll(type: string, payload: unknown) {
    const msg = JSON.stringify({ type, payload });
    for (const c of this.clients) {
      if (c.ws.readyState === WebSocket.OPEN) {
        c.ws.send(msg);
      }
    }
  }

  close() {
    this.wss?.close();
    this.clients.clear();
  }
}
