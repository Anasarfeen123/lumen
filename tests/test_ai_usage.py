import importlib.util,json,tempfile,unittest,time
from pathlib import Path
from unittest.mock import patch
spec=importlib.util.spec_from_file_location('usage',Path(__file__).resolve().parents[1]/'scripts/ai-usage.py');usage=importlib.util.module_from_spec(spec);spec.loader.exec_module(usage)
class UsageTest(unittest.TestCase):
 def test_codex_uses_newest_snapshot_per_limit(self):
  with tempfile.TemporaryDirectory() as folder:
   p=Path(folder)/'sessions';p.mkdir()
   def record(at,used):return {'timestamp':at,'payload':{'type':'token_count','rate_limits':{'limit_id':'codex','primary':{'used_percent':used,'resets_at':1793640000,'window_minutes':300},'secondary':{'used_percent':5,'resets_at':1794200000,'window_minutes':10080}}}}
   rows=[record('2026-11-02T10:00:00Z',10),{'payload':{'type':'user','text':'private prompt'}},record('2026-11-02T11:00:00Z',20)]
   (p/'one.jsonl').write_text('\n'.join(json.dumps(r) for r in rows)+'\n{truncated')
   result=usage.codex_windows(folder,0);self.assertEqual(len(result),2);self.assertEqual(next(w for w in result if w['label']=='5-hour')['usedPercent'],20);self.assertNotIn('private prompt',json.dumps(result))
 def test_invalid_percentage_and_missing_reset_are_not_invented(self):
  with tempfile.TemporaryDirectory() as folder:
   p=Path(folder)/'sessions';p.mkdir();(p/'a.jsonl').write_text(json.dumps({'timestamp':'2026-11-02T11:00:00Z','payload':{'type':'token_count','rate_limits':{'primary':{'used_percent':None,'resets_at':1793640000},'secondary':{'used_percent':10}}}}));self.assertEqual(usage.codex_windows(folder,0),[])
 def test_claude_block_is_explicitly_estimated(self):
  report={'blocks':[{'isActive':True,'endTime':'2026-11-02T15:00:00Z','totalTokens':12}]}
  r=usage.claude_windows(report,usage.timestamp('2026-11-02T14:00:00Z'))[0];self.assertTrue(r['estimated']);self.assertIsNone(r['usedPercent'])
  self.assertEqual(usage.claude_windows(report,usage.timestamp('2026-11-02T16:00:00Z')),[])
 def test_milliseconds_not_multiplied_twice(self):
  self.assertEqual(usage.timestamp(1793640000),1793640000000);self.assertEqual(usage.timestamp(1793640000000),1793640000000)
 def test_private_write(self):
  with tempfile.TemporaryDirectory() as folder:
   p=Path(folder)/'state.json';usage.write(p,{'x':1});self.assertEqual(p.stat().st_mode&0o777,0o600)
 def test_ccusage_only_when_it_is_the_only_source(self):
  with tempfile.TemporaryDirectory() as folder:
   now=int(time.time()*1000);log=Path(folder)/'a.jsonl';log.write_text('{}')
   live={'windows':[{'windowMinutes':300,'resetAt':now+60000}]};over={'windows':[{'windowMinutes':300,'resetAt':now-60000}]}
   self.assertFalse(usage.blocks_due({},live,now,folder));self.assertTrue(usage.blocks_due({},over,now,folder));self.assertTrue(usage.blocks_due({},{},now,folder))
   self.assertFalse(usage.blocks_due({'blocksUpdated':now-60000},over,now,folder));self.assertFalse(usage.blocks_due({'blocksUpdated':now+5000},{},now+20*60000,folder))
