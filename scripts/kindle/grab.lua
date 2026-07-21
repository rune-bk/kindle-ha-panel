-- grab.lua - exclusively grab the touchscreen and emit tap centers as "x y".
-- Self-terminates after RUN_SECS so it can never leave the screen grabbed.
local ffi = require("ffi")
ffi.cdef[[
  int open(const char *pathname, int flags);
  int ioctl(int fd, unsigned long request, void *arg);
  long read(int fd, void *buf, unsigned long count);
  int close(int fd);
  struct pollfd { int fd; short events; short revents; };
  int poll(struct pollfd *fds, unsigned long nfds, int timeout);
]]
local DEV = "/dev/input/event8"
local EVIOCGRAB = 0x40044590
local RUN_SECS = tonumber(arg[1]) or 30
local fd = ffi.C.open(DEV, 0)
if fd < 0 then io.stderr:write("open failed\n"); os.exit(1) end
local rc = ffi.C.ioctl(fd, EVIOCGRAB, ffi.new("int[1]", 1))
io.stderr:write("grabbed="..tostring(rc).." fd="..tostring(fd).." run="..RUN_SECS.."s\n"); io.stderr:flush()

local buf = ffi.new("uint8_t[16]")
local pfd = ffi.new("struct pollfd[1]")
pfd[0].fd = fd; pfd[0].events = 1   -- POLLIN
local tx, ty, taps = 0, 0, 0
local t0 = os.time()
while true do
  local pr = ffi.C.poll(pfd, 1, 400)     -- 400ms so RUN_SECS check is reliable
  if pr > 0 then
    local n = ffi.C.read(fd, buf, 16)
    if n == 16 then
      local typ  = buf[8]  + buf[9]*256
      local code = buf[10] + buf[11]*256
      local val  = buf[12] + buf[13]*256 + buf[14]*65536 + buf[15]*16777216
      if typ == 3 and code == 53 then tx = val end
      if typ == 3 and code == 54 then ty = val end
      if typ == 1 and code == 330 and val == 0 then
        taps = taps + 1
        io.write(tx.." "..ty.."\n"); io.flush()
      end
    end
  end
  if os.time() - t0 >= RUN_SECS then break end
end
io.stderr:write("done taps="..taps.."\n")
ffi.C.ioctl(fd, EVIOCGRAB, ffi.new("int[1]",0))
ffi.C.close(fd)
