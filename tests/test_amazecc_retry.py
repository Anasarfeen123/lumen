import sys,unittest
from pathlib import Path
from unittest.mock import patch
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'scripts'))
import amazecc
class RetryTest(unittest.TestCase):
 def test_connection_reset_retries_once(self):
  with patch.object(amazecc,'post_once',side_effect=[amazecc.ApiError('login: read ECONNRESET'),{'ok':True}]) as send,patch.object(amazecc.time,'sleep'):
   self.assertTrue(amazecc.post('http://local','login',{})['ok']);self.assertEqual(send.call_count,2)
 def test_invalid_credentials_never_retry(self):
  with patch.object(amazecc,'post_once',side_effect=amazecc.ApiError('Invalid Username / Password')) as send:
   with self.assertRaises(amazecc.ApiError):amazecc.post('http://local','login',{})
   self.assertEqual(send.call_count,1)
 def test_persistent_reset_stops_after_two_attempts(self):
  with patch.object(amazecc,'post_once',side_effect=amazecc.ApiError('ECONNRESET')) as send,patch.object(amazecc.time,'sleep'):
   with self.assertRaises(amazecc.ApiError):amazecc.post('http://local','login',{})
   self.assertEqual(send.call_count,2)

 def test_upstream_reset_hidden_by_generic_server_error_retries(self):
  with patch.object(amazecc,'post_once',side_effect=[amazecc.ApiError('Internal server error',status=500),{'ok':True}]) as send,patch.object(amazecc.time,'sleep'):
   self.assertTrue(amazecc.post('http://local','attendance',{})['ok']);self.assertEqual(send.call_count,2)
