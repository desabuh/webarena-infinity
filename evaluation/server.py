"""Server lifecycle management: start, wait, stop."""

import os
import signal
import subprocess
import sys
import time

import requests


def kill_port(port: int):
    """Kill any process listening on the given port (handles zombie servers)."""
    try:
        result = subprocess.run(
            ["lsof", "-ti", f":{port}"],
            capture_output=True, text=True, timeout=5,
        )
        pids = result.stdout.strip().split()
        for pid in pids:
            if pid:
                try:
                    os_pid = int(pid)
                    os.kill(os_pid, signal.SIGTERM)
                except (ValueError, ProcessLookupError, PermissionError):
                    pass
        if pids:
            time.sleep(0.5)
    except (subprocess.TimeoutExpired, FileNotFoundError):
        pass


def start_server(web_app_dir: str, port: int, log_path=None) -> subprocess.Popen:
    
    #Turnaround:
    #Each server is runned as a subprocess, writing stderr and stdout to PIPE, the
    #parent does not read from PIPE by code design (i don't know why???), this means
    # at some point the server will be blocked to write on a full PIPE and cannot respond to
    #GET /api/state/.
    #Solution was to redirect err and out on /dev/null or to log_file if requested


    kill_port(port)
    if log_path is None:
        return subprocess.Popen(
            [sys.executable, "-u", "server.py", "--port", str(port)],
            cwd=web_app_dir,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    with open(log_path, "ab") as log_file:  # child keeps its own inherited handle
        return subprocess.Popen(
            [sys.executable, "-u", "server.py", "--port", str(port)],
            cwd=web_app_dir,
            stdout=log_file,
            stderr=subprocess.STDOUT,
        )


def wait_for_server(port: int, host: str = "localhost", timeout: int = 10) -> bool:
    url = f"http://{host}:{port}/"
    deadline = time.time() + timeout
    while time.time() < deadline:
        try:
            r = requests.get(url, timeout=2)
            if r.status_code == 200:
                return True
        except requests.ConnectionError:
            pass
        time.sleep(0.5)
    return False


def stop_server(proc: subprocess.Popen):
    if proc.poll() is not None:
        return
    proc.terminate()
    try:
        proc.wait(timeout=5)
    except subprocess.TimeoutExpired:
        proc.kill()
        proc.wait()
