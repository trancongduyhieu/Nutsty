#!/usr/bin/env python3
"""
What changes when Nutsty runs as the Microsoft Store (MSIX) build.

Packaged, Windows redirects HKCU writes into the package, so the HKCU ...\\Run entry the portable
zip uses for "launch at login" is never seen by Explorer. The manifest declares a startup task
instead (packaging/windows/msix/AppxManifest.xml, TaskId below), which this module turns on and
off through Windows.ApplicationModel.StartupTask. A startup task starts Nutsty.exe without
arguments, so the hidden (--background) start is recognised from the activation kind.

All WinRT calls run on their own short-lived thread (an MTA), never on Qt's STA main thread.
Without pywinrt, or outside a package, everything here reports "not available".
"""
import sys
import threading

STARTUP_TASK_ID = "NutstyStartup"
_ACTIVATION_KIND_STARTUP_TASK = 1020  # Windows.ApplicationModel.Activation.ActivationKind.StartupTask


def _is_packaged():
    try:
        import platform_compat as pc
        return bool(pc.IS_MSIX)
    except Exception:
        return False


def _run_off_thread(fn, timeout=5.0, default=None):
    box = {"value": default}

    def work():
        try:
            box["value"] = fn()
        except Exception as e:
            sys.stderr.write(f"win_package: {e}\n")

    t = threading.Thread(target=work, name="nutsty-winrt-package", daemon=True)
    t.start()
    t.join(timeout)
    return box["value"]


def _with_task(action):
    """Runs action(task, StartupTaskState) on the startup task and returns its result."""
    import asyncio
    from winrt.windows.applicationmodel import StartupTask, StartupTaskState

    async def go():
        task = await StartupTask.get_async(STARTUP_TASK_ID)
        return await action(task, StartupTaskState)

    return asyncio.run(go())


def startup_task_state():
    """'enabled', 'disabled', 'disabled_by_user', 'disabled_by_policy', 'enabled_by_policy' or None."""
    if not _is_packaged():
        return None

    async def read(task, states):
        names = {
            int(states.ENABLED): "enabled",
            int(states.DISABLED): "disabled",
            int(states.DISABLED_BY_USER): "disabled_by_user",
            int(states.DISABLED_BY_POLICY): "disabled_by_policy",
            int(states.ENABLED_BY_POLICY): "enabled_by_policy",
        }
        return names.get(int(task.state))

    return _run_off_thread(lambda: _with_task(read))


def startup_task_supported():
    return startup_task_state() is not None


def is_startup_task_enabled():
    return startup_task_state() in ("enabled", "enabled_by_policy")


def set_startup_task_enabled(enabled):
    """True when the task now matches `enabled`. A task the user turned off in Task Manager
    (disabled_by_user) cannot be turned back on from the app: Windows keeps that choice."""
    if not _is_packaged():
        return False

    async def apply(task, states):
        if enabled:
            if int(task.state) == int(states.DISABLED):
                await task.request_enable_async()
            return int(task.state) in (int(states.ENABLED), int(states.ENABLED_BY_POLICY))
        if int(task.state) == int(states.ENABLED):
            task.disable()
        return int(task.state) != int(states.ENABLED)

    return bool(_run_off_thread(lambda: _with_task(apply)))


def launched_by_startup_task():
    """True when Windows started this process through the startup task (sign-in)."""
    if not _is_packaged():
        return False

    def read():
        from winrt.windows.applicationmodel import AppInstance
        import winrt.windows.applicationmodel.activation  # noqa: F401  (projects the args' type)
        args = AppInstance.get_activated_event_args()
        return args is not None and int(args.kind) == _ACTIVATION_KIND_STARTUP_TASK

    return bool(_run_off_thread(read, timeout=3.0, default=False))
