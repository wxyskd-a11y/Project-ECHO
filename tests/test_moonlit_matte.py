"""Run from repository root with the matting interpreter. No network required."""
from pathlib import Path
import sys, unittest
import numpy as np
from PIL import Image
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scripts'))
import moonlit_matte as mm

class Matte(unittest.TestCase):
    def test_noop_and_local(self):
        # Even pure white paint on the other side of an ink stroke must survive.
        a = np.full((100,100,4),255,np.uint8)
        a[:5] = 0
        a[20:40,40:60,:3] = 32
        a[23:37,43:57,:3] = 255
        im = Image.fromarray(a)
        np.testing.assert_array_equal(mm.patch_rgba(im, {}),a)
        b = mm.patch_rgba(im, {'background':[[47,28]]})
        self.assertEqual(b[28,47,3],0)
        np.testing.assert_array_equal(a[:,60:],b[:,60:])
        np.testing.assert_array_equal(a[:20],b[:20])
        with self.assertRaises(ValueError):
            mm.patch_rgba(im, {'background':[[99,99]]})
    def test_art(self):
        d=Path('runtime/moon')
        for k in ['master','fold','close','Nimbus']:
            a=np.array(Image.open(d/'clean'/(k+'.png')))
            self.assertEqual(a.shape,(1672,941,4))
            np.testing.assert_array_equal(a,mm.patch_rgba(Image.fromarray(a),{}))
            np.testing.assert_array_equal(a[:,:,3],np.asarray(Image.open(d/'deliver/Art'/(k+'_alpha.png'))))
            if k=='Nimbus':
                self.assertEqual(a[293,813,3],255)
                self.assertEqual(a[296,464,3],0)
                continue
            self.assertEqual(a[293,813,3],0)
            for x,y in mm.COMMON+mm.EXTRA[k]:
                self.assertLess(a[y,x,3],50,(k,x,y))
            raw=np.asarray(Image.open(d/'source'/(k+'.png')).convert('RGB'))
            for x,y in [(464,296),(421,275),(459,155),(462,620),(460,789)]:
                self.assertEqual(a[y,x,3],255)
                np.testing.assert_array_equal(a[y,x,:3],raw[y,x])
if __name__=='__main__':unittest.main()