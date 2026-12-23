"""Private, single-window Wayland sink for Godot 4.8 + Mesa software rendering.

For Linux builders without X11 or a compositor. No listening socket, window
manager, input or screen capture. Godot's movie writer reads its own framebuffer.
Only the core and xdg-shell requests used by this renderer are supported.
"""
import os
import socket
import struct
import subprocess
import time

GLOBALS = {"wl_compositor": 4, "wl_shm": 1, "wl_seat": 5, "wl_output": 3,
           "xdg_wm_base": 2, "wl_subcompositor": 1, "wl_data_device_manager": 3}
CREATES = {
    ("wl_compositor", 0): "wl_surface", ("wl_compositor", 1): "wl_region",
    ("xdg_wm_base", 2): "xdg_surface", ("wl_shm", 0): "wl_shm_pool",
    ("wl_shm_pool", 0): "wl_buffer", ("wl_data_device_manager", 1): "wl_data_device",
}
DESTROYS = {("wl_shm_pool", 1)} | {(name, 0) for name in (
    "wl_surface", "wl_buffer", "xdg_toplevel", "xdg_surface", "xdg_wm_base", "wl_region",
)}


def encode(*fields):
    """Wayland messages use native 32-bit words and length-prefixed padded strings."""
    data = bytearray()
    for field in fields:
        if isinstance(field, str):
            raw = field.encode() + b"\0"
            data += struct.pack("I", len(raw)) + raw + bytes(-len(raw) % 4)
        else:
            data += struct.pack("I", field)
    return data


def serve(connection):
    objects = {1: "wl_display"}
    pending = []

    def event(obj, opcode, *args):
        body = encode(*args)
        return encode(obj, (len(body) + 8) << 16 | opcode) + body

    def write(message):
        while message:
            del message[:os.write(connection.fileno(), message)]

    def send(obj, opcode, *args):
        write(event(obj, opcode, *args))

    def done(callback):
        # Deliver done and delete_id together, including on the final round trip.
        write(event(callback, 0, 0) + event(1, 1, callback))

    stream = bytearray()
    last_event = time.monotonic()
    while True:
        try:
            packet = connection.recv(65536)
        except TimeoutError:
            if time.monotonic() - last_event > 60:
                raise
            # Give Godot's blocking Wayland thread an event during shutdown.
            for obj, name in list(objects.items()):
                if name == "xdg_wm_base":
                    send(obj, 0, 2)  # ping
            continue
        if not packet:
            return
        last_event = time.monotonic()
        stream.extend(packet)
        while len(stream) >= 8:
            obj, header = struct.unpack_from("II", stream)
            size = header >> 16
            if size < 8 or size % 4:
                raise ValueError("Invalid Wayland message size")
            if len(stream) < size:
                break
            args = struct.unpack_from(f"{size // 4 - 2}I", stream, 8)
            del stream[:size]
            request = (objects[obj], header & 65535)
            if request == ("wl_display", 0):  # sync
                done(args[0])
            elif request == ("wl_display", 1):  # get_registry
                objects[args[0]] = "wl_registry"
                for index, (name, version) in enumerate(GLOBALS.items(), 1):
                    send(args[0], 0, index, name, version)
            elif request == ("wl_registry", 0):  # bind
                name = list(GLOBALS)[args[0] - 1]
                target = args[-1]
                objects[target] = name
                if name == "wl_shm":
                    send(target, 0, 0)  # ARGB8888
                    send(target, 0, 1)  # XRGB8888
                elif name == "wl_seat":
                    send(target, 0, 0)
                elif name == "wl_output":
                    send(target, 0, 0, 0, 500, 280, 0, "Mesa", "Offscreen", 0)
                    send(target, 1, 3, 1920, 1080, 60000)
                    if args[-2] >= 2:
                        send(target, 3, 1)
                        send(target, 2)
            elif request == ("xdg_surface", 1):  # get_toplevel, let client choose size
                objects[args[0]] = "xdg_toplevel"
                send(args[0], 0, 0, 0, 0)
                send(obj, 0, 1)
            elif request == ("wl_surface", 1) and args[0]:  # immediately release unused buffer
                send(args[0], 0)
            elif request == ("wl_surface", 3):  # frame
                pending.append(args[0])
            elif request == ("wl_surface", 6):  # commit
                for callback in pending:
                    done(callback)
                pending.clear()
            elif request in CREATES:
                objects[args[0]] = CREATES[request]
            elif request in DESTROYS:
                del objects[obj]
                send(1, 1, obj)


def run(cmd, cwd, output, data_home):
    server, client = socket.socketpair()
    with server, client:
        # Select the software device directly. GPU probes cannot share this connection.
        env = dict(os.environ, WAYLAND_SOCKET=str(client.fileno()), WAYLAND_DISPLAY="offscreen",
                   LIBGL_ALWAYS_SOFTWARE="1", DRI_PRIME="0", XDG_DATA_HOME=str(data_home))
        with subprocess.Popen(cmd, cwd=cwd, stdout=output, stderr=subprocess.STDOUT,
                              pass_fds=(client.fileno(),), env=env) as godot:
            client.close()
            server.settimeout(0.5)
            try:
                try:
                    serve(server)
                except (BrokenPipeError, ConnectionResetError):
                    # The client can close after the last sync. Check its exit and log.
                    pass
                return godot.wait(timeout=30)
            finally:
                if godot.poll() is None:
                    godot.kill()
