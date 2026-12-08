import subprocess, sys
# usage: launch.py <outprefix> <deadline_sec> -- cmd...
prefix, deadline = sys.argv[1], int(sys.argv[2])
cmd = sys.argv[4:]
with open(prefix + ".stdout", "wb") as so, open(prefix + ".stderr", "wb") as se:
    p = subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=so, stderr=se, close_fds=True, start_new_session=True)
    open(prefix + ".pid", "w").write(str(p.pid))
    try:
        rc = p.wait(timeout=deadline)
    except subprocess.TimeoutExpired:
        print("TIMEOUT launcher pid=%d" % p.pid, flush=True)
        sys.exit(124)
print("launcher rc=%d" % rc)
sys.exit(rc)
