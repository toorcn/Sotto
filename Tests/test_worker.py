import io
from pathlib import Path
import struct
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "Engine"))
from reader import request, readable


class Worker(unittest.TestCase):
    def test_caption(self):
        self.assertEqual(readable("  I  BELIEVE I'M HERE "), "I believe I'm here")
        self.assertEqual(readable("<unk>"), "")

    def test_packet(self):
        payload = bytes(12*96*96)
        final, data = request(io.BytesIO(struct.pack(">BI",1,12)+payload))
        self.assertEqual(data.shape, (12,96,96))
        self.assertTrue(final)
        self.assertIsNone(request(io.BytesIO(b"")))
        with self.assertRaises(EOFError):
            request(io.BytesIO(struct.pack(">BI",1,12)+payload[:-1]))
        for flag, n in [(0, 0), (1, 321), (2, 11), (3, 2), (4, 28)]:
            with self.assertRaises(ValueError):
                request(io.BytesIO(struct.pack(">BI",flag,n)))

    def test_calibration_framing(self):
        payload = struct.pack(">II",12,4)+b"test"+bytes(12*96*96)
        kind, clips = request(io.BytesIO(struct.pack(">BI",2,10)+payload*10))
        self.assertEqual(kind,2)
        self.assertEqual(len(clips),10)
        self.assertEqual(clips[0][1],"test")
        self.assertEqual(request(io.BytesIO(struct.pack(">BI",3,0))), (3,None))


if __name__=="__main__":
    unittest.main()
