import unittest
from core import parse_pr, build_unfurls
class UnfurlTests(unittest.TestCase):
    def test_scope_and_launch_marker(self):
        links = [{'url':x} for x in ['https://github.com/example/project/pull/123/files#diff-a','https://github.com/other/repo/pull/1','https://github.com.evil.test/example/project/pull/1']]
        result = build_unfurls({'links':links}, ['example/project'])
        self.assertEqual(len(result),1)
        button = next(iter(result.values()))['blocks'][0]['accessory']
        self.assertEqual(button['text']['text'],'Open in PR Viewer')
        self.assertEqual(button['url'],'https://github.com/example/project/pull/123/files?prviewer_open=1#diff-a')
    def test_bypass_removed_and_query_preserved(self):
        url='https://github.com/example/project/pull/1?x=y&prviewer_browser=1'
        result=build_unfurls({'links':[{'url':url}]},['example/project'])
        self.assertEqual(result[url]['blocks'][0]['accessory']['url'],'https://github.com/example/project/pull/1?x=y&prviewer_open=1')
    def test_reject_non_pr_and_invalid_origins(self):
        for url in ['https://github.com/example/project/issues/1','https://user@github.com/example/project/pull/1','https://github.com:443/example/project/pull/1','http://github.com/example/project/pull/1','https://github.com/example/project/pull/0','invalid']:
            self.assertIsNone(parse_pr(url))
    def test_empty_scope(self):
        self.assertEqual(build_unfurls({'links':[{'url':'https://github.com/example/project/pull/1'}]},[]),{})
if __name__=='__main__': unittest.main()
