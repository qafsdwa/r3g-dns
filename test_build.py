import unittest
from build import compile_names, render
class Tests(unittest.TestCase):
    def test_hosts(self):
        self.assertEqual(compile_names('127.0.0.1 localhost\n::1 localhost\n127.0.0.1 AD.test. # ok\n0.0.0.0 ad.test'), ['ad.test'])
    def test_allow(self):
        self.assertEqual(compile_names('127.0.0.1 ad.site.test notsite.test','site.test','site.test\nfoo.site.test'),['notsite.test'])
    def test_protect(self):
        self.assertEqual(compile_names('','', 'raw.githubusercontent.com\ngithub.com'), [])
    def test_fail(self):
        for x in ('<html>', '127.0.0.1 *.test','1.2.3.4 x.test',':: 1.2.3.4',':: bad..test',':: a.test/x'):
            with self.assertRaises(ValueError):
                compile_names(x)
    def test_dual(self):
        self.assertEqual(render(['ad.test']), '0.0.0.0 ad.test\n:: ad.test\n')
