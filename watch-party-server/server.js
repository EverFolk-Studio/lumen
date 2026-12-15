const http = require("http");
const { WebSocketServer } = require("ws");

const PORT = Number(process.env.PORT || 8787);
const rooms = new Map();

function getOrCreateRoom(code, mediaKey, title) {
  let room = rooms.get(code);
  if (!room) {
    room = {
      code,
      mediaKey: mediaKey || "",
      title: title || "",
      isPlaying: false,
      positionSeconds: 0,
      updatedAt: Date.now(),
      clients: new Map(), // ws -> { id, name }
      cleanupTimer: null,
    };
    rooms.set(code, room);
  }
  if (room.cleanupTimer) {
    clearTimeout(room.cleanupTimer);
    room.cleanupTimer = null;
  }
  return room;
}

function broadcast(room, payload, excludeWs = null) {
  const data = JSON.stringify(payload);
  for (const [client] of room.clients) {
    if (client !== excludeWs && client.readyState === 1) {
      client.send(data);
    }
  }
}

function participantsList(room) {
  return Array.from(room.clients.values()).map((c) => c.name);
}

const server = http.createServer((req, res) => {
  if (req.url === "/health") {
    res.writeHead(200, { "Content-Type": "application/json" });
    res.end(JSON.stringify({ status: "ok", rooms: rooms.size }));
    return;
  }
  res.writeHead(200, { "Content-Type": "text/plain" });
  res.end("Lumen Watch Party WebSocket Server\n");
});

const wss = new WebSocketServer({ server });

wss.on("connection", (ws, req) => {
  let activeRoom = null;
  const clientId = Math.random().toString(36).slice(2, 10);

  ws.on("message", (raw) => {
    let msg;
    try {
      msg = JSON.parse(raw.toString());
    } catch {
      return;
    }

    if (msg.type === "join" && typeof msg.room === "string") {
      const code = msg.room.trim().toUpperCase().slice(0, 12);
      if (!code) return;
      const name = (typeof msg.name === "string" && msg.name.trim()) ? msg.name.trim().slice(0, 32) : "Invitado";
      activeRoom = getOrCreateRoom(code, msg.mediaKey, msg.title);
      activeRoom.clients.set(ws, { id: clientId, name });

      // Estimate current live position if room is playing
      let estimatedPos = activeRoom.positionSeconds;
      if (activeRoom.isPlaying) {
        estimatedPos += (Date.now() - activeRoom.updatedAt) / 1000;
      }

      ws.send(JSON.stringify({
        type: "state",
        room: activeRoom.code,
        isPlaying: activeRoom.isPlaying,
        positionSeconds: estimatedPos,
        participants: participantsList(activeRoom),
        mediaKey: activeRoom.mediaKey,
        title: activeRoom.title,
      }));

      broadcast(activeRoom, {
        type: "participants",
        participants: participantsList(activeRoom),
      }, ws);
      return;
    }

    if (!activeRoom) return;

    if (msg.type === "sync") {
      const action = msg.action; // "play" | "pause" | "seek"
      const pos = typeof msg.positionSeconds === "number" ? Math.max(0, msg.positionSeconds) : 0;
      if (action === "play") activeRoom.isPlaying = true;
      if (action === "pause") activeRoom.isPlaying = false;
      activeRoom.positionSeconds = pos;
      activeRoom.updatedAt = Date.now();

      const sender = activeRoom.clients.get(ws)?.name || "Alguien";
      broadcast(activeRoom, {
        type: "sync",
        action,
        positionSeconds: pos,
        isPlaying: activeRoom.isPlaying,
        sender,
      }, ws);
    }
  });

  ws.on("close", () => {
    if (!activeRoom) return;
    activeRoom.clients.delete(ws);
    if (activeRoom.clients.size === 0) {
      const roomCode = activeRoom.code;
      activeRoom.cleanupTimer = setTimeout(() => {
        const r = rooms.get(roomCode);
        if (r && r.clients.size === 0) rooms.delete(roomCode);
      }, 60_000);
    } else {
      broadcast(activeRoom, {
        type: "participants",
        participants: participantsList(activeRoom),
      });
    }
  });
});

server.listen(PORT, "0.0.0.0", () => {
  console.log(`Lumen Watch Party listening on :${PORT}`);
});
