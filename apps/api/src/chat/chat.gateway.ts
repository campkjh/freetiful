import {
  WebSocketGateway,
  WebSocketServer,
  SubscribeMessage,
  OnGatewayConnection,
  OnGatewayDisconnect,
  OnGatewayInit,
  ConnectedSocket,
  MessageBody,
} from '@nestjs/websockets';
import { Ack } from '@nestjs/websockets/decorators/ack.decorator';
import { Server, Socket } from 'socket.io';
import { JwtService } from '@nestjs/jwt';
import { HttpException } from '@nestjs/common';
import { ChatService } from './chat.service';
import { ChatRealtimeService } from './chat-realtime.service';
import { SendMessageDto } from './dto/chat.dto';

const defaultSocketOrigins = [
  'http://localhost:3000',
  'http://localhost:4000',
  'http://localhost:8100',
  'http://localhost:8081',
  'http://localhost',
  'https://localhost',
  'capacitor://localhost',
  'ionic://localhost',
  'https://freetiful.com',
  'https://www.freetiful.com',
];

interface AuthenticatedSocket extends Socket {
  userId?: string;
}

@WebSocketGateway({
  cors: {
    origin: Array.from(new Set([...(process.env.ALLOWED_ORIGINS?.split(',') ?? []), ...defaultSocketOrigins])),
    credentials: true,
  },
  namespace: '/chat',
  pingInterval: 10000,
  pingTimeout: 5000,
})
export class ChatGateway implements OnGatewayConnection, OnGatewayDisconnect, OnGatewayInit {
  @WebSocketServer()
  server: Server;

  constructor(
    private jwtService: JwtService,
    private chatService: ChatService,
    private chatRealtimeService: ChatRealtimeService,
  ) {}

  afterInit(server: Server) {
    this.chatRealtimeService.setServer(server);
  }

  async handleConnection(client: AuthenticatedSocket) {
    try {
      const token =
        client.handshake.auth?.token ||
        client.handshake.headers?.authorization?.replace('Bearer ', '');

      if (!token) {
        client.disconnect();
        return;
      }

      const payload = this.jwtService.verify(token);
      client.userId = payload.sub;

      this.chatRealtimeService.trackUserSocket(payload.sub, client.id);
    } catch {
      client.disconnect();
    }
  }

  handleDisconnect(client: AuthenticatedSocket) {
    if (client.userId) {
      this.chatRealtimeService.untrackUserSocket(client.userId, client.id);
    }
  }

  @SubscribeMessage('joinRoom')
  async handleJoinRoom(
    @ConnectedSocket() client: AuthenticatedSocket,
    @MessageBody() data: { roomId: string },
  ) {
    if (!client.userId) return;
    client.join(`room:${data.roomId}`);

    // Marking read should never block room entry on low-end devices.
    this.chatService.markAsRead(data.roomId, client.userId).catch(() => undefined);
    this.server.to(`room:${data.roomId}`).emit('userRead', {
      roomId: data.roomId,
      userId: client.userId,
    });
  }

  @SubscribeMessage('leaveRoom')
  handleLeaveRoom(
    @ConnectedSocket() client: AuthenticatedSocket,
    @MessageBody() data: { roomId: string },
  ) {
    client.leave(`room:${data.roomId}`);
  }

  @SubscribeMessage('sendMessage')
  async handleSendMessage(
    @ConnectedSocket() client: AuthenticatedSocket,
    @MessageBody() data: { roomId: string } & SendMessageDto,
    @Ack() ack?: (response: { ok: boolean; message?: unknown; error?: string; code?: string; kind?: string; label?: string; warnings?: number }) => void,
  ) {
    if (!client.userId) {
      ack?.({ ok: false, error: '인증이 필요합니다' });
      return;
    }

    try {
      const { roomId, ...dto } = data;
      const message = await this.chatService.sendMessage(roomId, client.userId, dto);

      // Broadcast to all users in the room
      this.server.to(`room:${roomId}`).emit('newMessage', message);
      ack?.({ ok: true, message });

      // Notify connected room-list screens without forcing a room-list refetch.
      const memberIds =
        Array.isArray((message as any).__participantIds)
          ? (message as any).__participantIds
          : await this.chatService.getRoomMemberIds(roomId);
      this.chatRealtimeService.rememberRoomMembers(roomId, memberIds);
      for (const memberId of memberIds) {
        this.chatRealtimeService.emitToUser(memberId, 'newMessage', message);
      }
    } catch (error) {
      const message = error instanceof Error ? error.message : '메시지 전송에 실패했습니다';
      // 연락처 막힘·거래 정지(261208) — 웹이 경고창을 띄우도록 code·횟수를 같이 돌려준다
      const body = error instanceof HttpException ? error.getResponse() : null;
      const extra = body && typeof body === 'object' && typeof (body as any).code === 'string'
        ? { code: (body as any).code, kind: (body as any).kind, label: (body as any).label, warnings: (body as any).warnings }
        : {};
      ack?.({ ok: false, error: message, ...extra });
      client.emit('messageError', { roomId: data.roomId, error: message, ...extra });
    }
  }

  @SubscribeMessage('editMessage')
  async handleEditMessage(
    @ConnectedSocket() client: AuthenticatedSocket,
    @MessageBody() data: { messageId: string; roomId: string; content: string },
  ) {
    if (!client.userId) return;

    const updated = await this.chatService.editMessage(data.messageId, client.userId, {
      content: data.content,
    });

    this.server.to(`room:${data.roomId}`).emit('messageEdited', updated);
  }

  @SubscribeMessage('deleteMessage')
  async handleDeleteMessage(
    @ConnectedSocket() client: AuthenticatedSocket,
    @MessageBody() data: { messageId: string; roomId: string },
  ) {
    if (!client.userId) return;

    await this.chatService.deleteMessage(data.messageId, client.userId);
    this.server.to(`room:${data.roomId}`).emit('messageDeleted', { messageId: data.messageId });
  }

  @SubscribeMessage('addReaction')
  async handleReaction(
    @ConnectedSocket() client: AuthenticatedSocket,
    @MessageBody() data: { messageId: string; roomId: string; emoji: string },
  ) {
    if (!client.userId) return;

    const result = await this.chatService.addReaction(data.messageId, client.userId, {
      emoji: data.emoji,
    });

    this.server.to(`room:${data.roomId}`).emit('reactionUpdate', {
      messageId: data.messageId,
      userId: client.userId,
      ...result,
    });
  }

  @SubscribeMessage('typing')
  async handleTyping(
    @ConnectedSocket() client: AuthenticatedSocket,
    @MessageBody() data: { roomId: string; isTyping: boolean },
  ) {
    if (!client.userId) return;

    client.to(`room:${data.roomId}`).emit('userTyping', {
      userId: client.userId,
      isTyping: data.isTyping,
    });

    // 채팅 목록 화면에도(방 id 포함) — 이 방 멤버일 때만 보낸다(남의 방 '입력 중' 위조 방지).
    let ids = this.chatRealtimeService.cachedRoomMembers(data.roomId);
    if (!ids) {
      try {
        ids = await this.chatService.getRoomMemberIds(data.roomId);
        this.chatRealtimeService.rememberRoomMembers(data.roomId, ids);
      } catch {
        return;
      }
    }
    if (!ids.includes(client.userId)) return;
    this.chatRealtimeService.emitRoomTyping(data.roomId, client.userId, !!data.isTyping, ids);
  }

  @SubscribeMessage('markRead')
  async handleMarkRead(
    @ConnectedSocket() client: AuthenticatedSocket,
    @MessageBody() data: { roomId: string },
  ) {
    if (!client.userId) return;

    await this.chatService.markAsRead(data.roomId, client.userId);
    this.server.to(`room:${data.roomId}`).emit('userRead', {
      roomId: data.roomId,
      userId: client.userId,
    });
  }
}
