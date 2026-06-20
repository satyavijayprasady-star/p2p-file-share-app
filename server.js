const io = require("socket.io")(3000, {
  cors: { origin: "*" },
});

console.log("Signaling Server chal raha hai port 3000 par...");

io.on("connection", (socket) => {
  socket.on("join-room", (roomId) => {
    socket.join(roomId);
    console.log(`User joined room: ${roomId}`);
  });

  socket.on("signal", (data) => {
    socket.to(data.roomId).emit("signal", {
      signal: data.signal,
    });
  });
});