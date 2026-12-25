#!/usr/bin/env python3
"""Local usage/reset snapshots. No auth files, prompts, requests or message text
are emitted. ccusage is always invoked offline; only structured rate-limit
metadata is read from Codex JSONL records. Claude block ends are estimates.
"""
import argparse
import datetime as dt
import json
import os
from pathlib import Path
import shutil
import subprocess
import time

STATE=Path(os.environ.get('XDG_STATE_HOME') or Path.home()/'.local/state')/'lumen'

def read(path,default=None):
    try:return json.loads(Path(path).read_text())
    except (OSError,ValueError):return default

def write(path,data):
    path=Path(path);path.parent.mkdir(parents=True,exist_ok=True)
    tmp=path.with_suffix('.'+str(os.getpid())+'.tmp')
    fd=os.open(tmp,os.O_WRONLY|os.O_CREAT|os.O_TRUNC,0o600)
    with os.fdopen(fd,'w') as stream:json.dump(data,stream)
    os.replace(tmp,path)

def timestamp(value):
    try:
        if isinstance(value,(int,float)):return float(value)*(1000 if value<1e11 else 1)
        return dt.datetime.fromisoformat(str(value).replace('Z','+00:00')).timestamp()*1000
    except (ValueError,TypeError,OverflowError):return None

def codex_files(root):
    files=[]
    for folder in (Path(root)/'sessions',Path(root)/'archived_sessions'):
        if folder.exists():files.extend(folder.rglob('*.jsonl'))
    return files

def changed(files,since):
    """Has any of these logs been written since then? (Cheap: none is read.)"""
    for path in files:
        try:
            if path.stat().st_mtime*1000>=since:return True
        except OSError:continue
    return False

def codex_windows(root,now):
    found={}
    files=codex_files(root)
    def modified(path):
        try:return path.stat().st_mtime
        except OSError:return 0
    for path in sorted(files,key=modified,reverse=True)[:24]:
        try:
            with path.open('rb') as stream:
                stream.seek(max(0,path.stat().st_size-192000));lines=stream.read().splitlines()
        except OSError:continue
        for line in lines:
            if b'"token_count"' not in line or b'"rate_limits"' not in line:continue
            try:record=json.loads(line)
            except ValueError:continue
            payload=record.get('payload') or {}
            if not isinstance(payload,dict) or payload.get('type')!='token_count':continue
            limits=payload.get('rate_limits') or {}
            if not isinstance(limits,dict):continue
            observed=timestamp(record.get('timestamp'))
            if not observed:continue
            limit_id=str(limits.get('limit_id') or 'codex')
            for name in ('primary','secondary'):
                window=limits.get(name)
                if not isinstance(window,dict):continue
                reset=timestamp(window.get('resets_at'))
                used=window.get('used_percent')
                if not reset or not isinstance(used,(int,float)) or not 0<=used<=100:continue
                key='codex:'+limit_id+':'+name
                if found.get(key,{}).get('observedAt',0)>observed:continue
                mins=window.get('window_minutes')
                label=('Weekly' if mins and mins>=10080 else str(int(mins/60))+'-hour' if mins and mins>=60 else name.capitalize())
                found[key]=dict(id=key,provider='Codex',label=label,usedPercent=used,resetAt=reset,observedAt=observed,estimated=False,source='Recorded account limit',windowMinutes=mins)
    return list(found.values())

def ccusage_path():
    configured=os.environ.get('LUMEN_CCUSAGE_BIN')
    local=Path(os.environ.get('XDG_DATA_HOME') or Path.home()/'.local/share')/'lumen/ccusage/node_modules/.bin/ccusage'
    return configured or (str(local) if local.exists() else shutil.which('ccusage'))

def invoke(executable,args):
    try:
        run=subprocess.run([executable,*args],capture_output=True,text=True,timeout=45,env=dict(os.environ,NO_COLOR='1'))
        if run.returncode:return None
        return json.loads(run.stdout)
    except (OSError,ValueError,subprocess.TimeoutExpired):return None

def claude_windows(report,now):
    out=[]
    for block in (report or {}).get('blocks',[]):
        end=timestamp(block.get('endTime'))
        if not block.get('isActive') or not end or end<=now:continue
        out.append(dict(id='claude:block',provider='Claude Code',label='5-hour block',usedPercent=None,resetAt=end,observedAt=now,estimated=True,source='ccusage estimate',tokens=block.get('totalTokens'),windowMinutes=300))
    return out

def blocks_due(cached,account,now,projects):
    """ccusage reads your whole Claude history (gigabytes): only when it's the
    one source for the 5-hour window, there's something new, and not often."""
    if any(isinstance(w,dict) and w.get('windowMinutes')==300 and (w.get('resetAt') or 0)>now for w in account.get('windows',[])):return False
    last=cached.get('blocksUpdated',0)
    return now-last>15*60000 and changed(Path(projects).rglob('*.jsonl'),last)

def snapshot(reports=False):
    now=int(time.time()*1000);binary=ccusage_path()
    previous=read(STATE/'ai-usage.json',{})
    home=os.environ.get('CODEX_HOME') or Path.home()/'.codex';scanned=previous.get('codexScanned',0)
    # Nothing new in the logs: what was found last time still stands
    if scanned and scanned<=now and not changed(codex_files(home),scanned-2000):windows=[w for w in previous.get('windows',[]) if w.get('provider')=='Codex' and not w.get('manual')]
    else:windows=codex_windows(home,now);scanned=now
    # Keep an observed window until after its deadline, even if its source
    # rollout rotates or is archived between polls.
    for old in previous.get('windows',[]):
        if old.get('provider')=='Codex' and old.get('resetAt',0)>now-3600000 and not any(w['id']==old.get('id') for w in windows):windows.append(old)
    cached=read(STATE/'ai-usage-ccusage.json',{})
    account=read(STATE/'claude-rate-limits.json',{})
    projects=Path(os.environ.get('CLAUDE_CONFIG_DIR') or Path.home()/'.claude')/'projects'
    fresh={}
    if binary and blocks_due(cached,account,now,projects):fresh['blocks']=invoke(binary,['blocks','--active','--json','--offline','--no-color'])
    # The day's and week's totals: only for the page that shows them
    if binary and reports and (now-cached.get('weeklyUpdated',0)>5*60000 or 'weeklyReport' not in cached):
        fresh['report']=invoke(binary,['daily','--last','1','--by-agent','--json','--offline','--no-color'])
        fresh['weeklyReport']=invoke(binary,['weekly','--last','1','--by-agent','--json','--offline','--no-color'])
    for key,value in fresh.items():
        if value is not None:cached[key]=value;cached[dict(blocks='blocksUpdated',report='reportUpdated',weeklyReport='weeklyUpdated')[key]]=now
    if any(v is not None for v in fresh.values()):
        cached['updated']=now;write(STATE/'ai-usage-ccusage.json',cached)
    claude=claude_windows(cached.get('blocks'),now)
    for window in claude:window['observedAt']=cached.get('blocksUpdated',cached.get('updated',now))
    reported=[w for w in account.get('windows',[]) if isinstance(w,dict) and w.get('provider')=='Claude Code' and isinstance(w.get('resetAt'),(int,float)) and isinstance(w.get('usedPercent'),(int,float))]
    windows+=reported
    if not any(w.get('windowMinutes')==300 for w in reported):windows+=claude
    # Keep a recently elapsed captured window briefly so the due reminder can fire.
    for old in previous.get('windows',[]):
        if old.get('provider')=='Claude Code' and not old.get('estimated') and 0<=now-old.get('resetAt',0)<120000 and not any(w.get('id')==old.get('id') for w in windows):windows.append(old)
    manual=read(STATE/'ai-usage-manual.json',{})
    for provider,value in manual.items():
        reset=value.get('resetAt',0)
        if reset<now-86400000:continue
        windows.append(dict(id='manual:'+provider,provider=provider,label='Your reminder',usedPercent=None,resetAt=reset,observedAt=value.get('updated',now),estimated=False,manual=True,source='Set by you'))
    result=dict(updated=now,codexScanned=scanned,ccusageInstalled=bool(binary),ccusageVersion='20.0.47',windows=sorted(windows,key=lambda w:w['resetAt']),weeklyReport=cached.get('weeklyReport'),weeklyUpdated=cached.get('weeklyUpdated',0),report=cached.get('report'),reportUpdated=cached.get('reportUpdated',cached.get('updated',0)))
    write(STATE/'ai-usage.json',result)
    print(json.dumps(result))

def main():
    parser=argparse.ArgumentParser(description=__doc__);subs=parser.add_subparsers(dest='command',required=True)
    snap=subs.add_parser('snapshot');snap.add_argument('--reports',action='store_true',help='also the day and week totals (slow)')
    manual=subs.add_parser('manual');manual.add_argument('--provider',required=True);manual.add_argument('--at',required=True)
    remove=subs.add_parser('remove');remove.add_argument('--provider',required=True)
    args=parser.parse_args()
    if args.command=='snapshot':snapshot(args.reports);return
    provider=args.provider.strip()[:40]
    data=read(STATE/'ai-usage-manual.json',{})
    if not provider:print(json.dumps(dict(ok=False,error='Enter a provider name')));return
    if args.command=='remove':data.pop(provider,None)
    else:
        try:when=dt.datetime.strptime(args.at.strip(),'%Y-%m-%d %H:%M').astimezone()
        except ValueError:print(json.dumps(dict(ok=False,error='Use YYYY-MM-DD HH:MM in your local time')));return
        at=int(when.timestamp()*1000)
        if at<=time.time()*1000:print(json.dumps(dict(ok=False,error='Choose a future date and time')));return
        data[provider]=dict(resetAt=at,updated=int(time.time()*1000))
    write(STATE/'ai-usage-manual.json',data);print(json.dumps(dict(ok=True)))
if __name__=='__main__':main()
