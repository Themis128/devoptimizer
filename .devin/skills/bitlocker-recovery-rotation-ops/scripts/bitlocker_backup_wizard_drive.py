import argparse, json, os, time, traceback
import uiautomation as auto

parser = argparse.ArgumentParser(description='Drive the consumer BitLocker Microsoft-account backup wizard without plaintext export.')
parser.add_argument('--output', default=r'C:\Users\tbaltzakis\devin-scripts\bitlocker-backup-wizard-result.json')
parser.add_argument('--controls-log', default=r'C:\Users\tbaltzakis\devin-scripts\bitlocker-backup-wizard-controls.txt')
parser.add_argument('--timeout-seconds', type=int, default=30)
args = parser.parse_args()
OUT = args.output
LOG = args.controls_log
TIMEOUT_SECONDS = args.timeout_seconds

def safe(s):
    return (s or '').replace('\n', ' ').encode('unicode_escape').decode('ascii')[:220]

def write_result(**kw):
    data = {'timestamp': time.strftime('%Y-%m-%dT%H:%M:%S%z')}
    data.update(kw)
    with open(OUT, 'w', encoding='utf-8') as f:
        json.dump(data, f, indent=2)

def invoke_or_click(c):
    try:
        pat = c.GetInvokePattern()
        if pat:
            return bool(pat.Invoke(waitTime=0.5))
    except Exception:
        pass
    c.Click(simulateMove=False, waitTime=0.5)
    return True

def cancel_accidental_dialogs():
    # If anything other than the Microsoft-account row is ever activated, do not
    # allow plaintext export. This only cancels Print/Save dialogs; it never
    # confirms them.
    cancelled = []
    for title in ('Print', 'Save As', 'Save as'):
        dlg = auto.WindowControl(searchDepth=1, Name=title)
        if dlg.Exists(0, 0):
            try:
                cb = dlg.ButtonControl(searchDepth=10, Name='Cancel')
                if cb.Exists(0, 0):
                    invoke_or_click(cb)
                else:
                    dlg.SendKeys('{ESC}', waitTime=0.2)
                cancelled.append(title)
            except Exception:
                pass
    return cancelled

def control_exists(parent, name, timeout=2):
    c = parent.Control(searchDepth=15, Name=name)
    return c if c.Exists(timeout, 0.3) else None

try:
    for stale in (OUT, LOG):
        try: os.remove(stale)
        except OSError: pass

    write_result(state='started', keyMaterialWritten=False)
    try:
        os.startfile('windowsdefender:')
    except Exception as exc:
        write_result(state='error', error='windows_security_launch_failed: ' + type(exc).__name__, keyMaterialWritten=False)
        raise SystemExit(2)

    ws = auto.WindowControl(searchDepth=1, Name='Windows Security')
    if not ws.Exists(12, 0.5):
        write_result(state='error', error='windows_security_not_found', keyMaterialWritten=False)
        raise SystemExit(2)
    ws.SetActive()
    time.sleep(1)

    # Return to Home; the backup recommendation appears there when a recovery
    # protector lacks a Microsoft-account backup.
    home = ws.ListItemControl(searchDepth=12, Name='Home')
    if home.Exists(2, 0.3):
        invoke_or_click(home)
        time.sleep(2)

    backup = None
    for _ in range(10):
        backup = control_exists(ws, 'Back up recovery key', 1)
        if backup:
            break
        # Nudge the dashboard to reload, then return Home.
        ds = ws.ListItemControl(searchDepth=12, Name='Device security')
        if ds.Exists(0, 0):
            invoke_or_click(ds)
            time.sleep(1)
        if home.Exists(0, 0):
            invoke_or_click(home)
            time.sleep(1)
    if not backup:
        write_result(state='error', error='backup_recommendation_not_present', keyMaterialWritten=False)
        raise SystemExit(3)

    invoke_or_click(backup)
    wiz = auto.WindowControl(searchDepth=1, RegexName='^BitLocker Drive Encryption')
    if not wiz.Exists(12, 0.5):
        write_result(state='error', error='backup_wizard_not_found', keyMaterialWritten=False)
        raise SystemExit(4)
    wiz.SetActive()
    time.sleep(1)

    lines = []
    for c, depth in auto.WalkControl(wiz, includeTop=False, maxDepth=8):
        nm = safe(c.Name)
        if nm:
            lines.append('  ' * min(depth, 6) + f'{c.ControlTypeName}|{safe(c.ClassName)}|{safe(c.AutomationId)}|{nm}|{c.BoundingRectangle}')
    with open(LOG, 'w', encoding='utf-8') as f:
        f.write('\n'.join(lines[:160]))

    target = control_exists(wiz, 'Save to your Microsoft account', 3)
    if not target:
        write_result(state='error', error='microsoft_account_option_not_found', keyMaterialWritten=False)
        raise SystemExit(5)

    # Hard guard: never activate the plaintext-export rows.
    forbidden = []
    for nm in ('Save to a file', 'Print the recovery key'):
        if control_exists(wiz, nm, 0):
            forbidden.append(nm)

    invoke_or_click(target)
    time.sleep(2)
    cancelled = cancel_accidental_dialogs()

    success = None
    for _ in range(TIMEOUT_SECONDS):
        success = control_exists(wiz, 'Your recovery key has been saved.', 1)
        if success:
            break
        cancelled.extend(cancel_accidental_dialogs())
    if not success:
        write_result(state='error', error='backup_success_text_not_observed', cancelledDialogs=cancelled, forbiddenPresent=forbidden, keyMaterialWritten=False)
        raise SystemExit(6)

    finish = control_exists(wiz, 'Finish', 1)
    if finish:
        invoke_or_click(finish)
    else:
        try: wiz.SendKeys('{ESC}', waitTime=0.2)
        except Exception: pass

    write_result(state='backup_reported_saved', cancelledDialogs=cancelled, forbiddenPresent=forbidden, keyMaterialWritten=False)
except SystemExit:
    raise
except Exception as exc:
    write_result(state='error', error=type(exc).__name__ + ': ' + str(exc)[:240], trace=traceback.format_exc()[-1000:], keyMaterialWritten=False)
    raise
