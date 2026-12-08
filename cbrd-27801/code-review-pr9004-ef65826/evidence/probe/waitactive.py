import subprocess, sys, time
dl = time.time() + int(sys.argv[1]); pat = sys.argv[2]
while time.time() < dl:
    r = subprocess.run(["cubrid", "heartbeat", "list"], stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=30)
    if pat in r.stdout:
        print(r.stdout); sys.exit(0)
    time.sleep(2)
print("TIMEOUT"); print(r.stdout); sys.exit(1)
