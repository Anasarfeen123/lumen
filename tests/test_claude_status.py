import importlib.util,json,tempfile,unittest,subprocess,os
from pathlib import Path
spec=importlib.util.spec_from_file_location('status',Path(__file__).resolve().parents[1]/'scripts/claude-usage-status.py');status=importlib.util.module_from_spec(spec);spec.loader.exec_module(status)
class ClaudeStatusTest(unittest.TestCase):
 def test_both_windows_preserve_zero_and_real_reset(self):
  payload={'rate_limits':{'five_hour':{'used_percentage':0,'resets_at':1793640000},'seven_day':{'used_percentage':35.5,'resets_at':1794200000}},'prompt':'private prompt','workspace':{'current_dir':'private folder'}}
  result=status.normalize(payload,1793620000000);self.assertEqual(len(result),2);self.assertEqual(result[0]['usedPercent'],0);self.assertEqual(result[1]['label'],'Weekly');self.assertEqual(result[0]['resetAt'],1793640000000);self.assertNotIn('private',json.dumps(result))
 def test_missing_limits_stay_unknown(self):
  self.assertEqual(status.normalize({'rate_limits':{'five_hour':{'used_percentage':20}}}),[])
 def test_status_cache_is_quota_only_and_private(self):
  with tempfile.TemporaryDirectory() as folder:
   r=subprocess.run(['python3',status.__file__],input=json.dumps({'rate_limits':{'five_hour':{'used_percentage':10,'resets_at':1793640000},'seven_day':{'used_percentage':100,'resets_at':1794200000}},'session_id':'secret-session'}),capture_output=True,text=True,env=dict(os.environ,XDG_STATE_HOME=folder))
   self.assertIn('5h 10%',r.stdout);self.assertIn('Week 100%',r.stdout)
   p=Path(folder)/'lumen/claude-rate-limits.json';self.assertEqual(p.stat().st_mode&0o777,0o600);self.assertNotIn('secret-session',p.read_text())
