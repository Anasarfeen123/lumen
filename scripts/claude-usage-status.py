#!/usr/bin/env python3
"""Claude's documented status-line input -> local quota-only cache.

Only five_hour/seven_day percentages and reset times are retained. No prompt,
workspace, session ID, model response or authentication data is saved.
"""
import datetime as dt
import json
import os
from pathlib import Path
import sys
import time

def normalize(payload, observed=None):
    observed=observed or int(time.time()*1000)
    limits=payload.get('rate_limits') or {}
    if not isinstance(limits,dict):return []
    out=[]
    for key,label,minutes in [('five_hour','5-hour',300),('seven_day','Weekly',10080)]:
        value=limits.get(key)
        if not isinstance(value,dict):continue
        used=value.get('used_percentage');reset=value.get('resets_at')
        if not isinstance(used,(int,float)) or not 0<=used<=100:continue
        try:
            when=float(reset)*1000 if isinstance(reset,(int,float)) and reset<1e11 else float(reset) if isinstance(reset,(int,float)) else dt.datetime.fromisoformat(str(reset).replace('Z','+00:00')).timestamp()*1000
        except (ValueError,TypeError,OverflowError):continue
        out.append(dict(id='claude:'+key,provider='Claude Code',label=label,windowMinutes=minutes,usedPercent=used,resetAt=when,observedAt=observed,estimated=False,source='Claude account limit'))
    return out

def main():
    try:payload=json.load(sys.stdin)
    except (OSError,ValueError):return
    if not isinstance(payload,dict):return
    windows=normalize(payload)
    # A startup with no rate_limits must not erase the last reported windows.
    if windows or isinstance(payload.get('rate_limits'),dict):
        folder=Path(os.environ.get('XDG_STATE_HOME') or Path.home()/'.local/state')/'lumen';folder.mkdir(parents=True,exist_ok=True)
        target=folder/'claude-rate-limits.json';temp=folder/('claude-rate-limits.'+str(os.getpid())+'.tmp')
        fd=os.open(temp,os.O_WRONLY|os.O_CREAT|os.O_TRUNC,0o600)
        with os.fdopen(fd,'w') as stream:json.dump(dict(updated=int(time.time()*1000),windows=windows),stream)
        os.replace(temp,target)
    parts=[('5h' if w['windowMinutes']==300 else 'Week')+' '+format(w['usedPercent'],'.1f').rstrip('0').rstrip('.')+'%' for w in windows]
    print(' · '.join(parts) if parts else 'Claude usage · waiting for account limits')
if __name__=='__main__':main()
