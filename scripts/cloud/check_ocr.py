"""Verify both Korean OCR engines with synthetic text only."""
import io
import os
import subprocess
from pathlib import Path

import numpy as np
from paddleocr import PaddleOCR
from PIL import Image, ImageDraw, ImageFont


def main():
    sample = "매장 매출 12345"
    image = Image.new("RGB", (620, 115), "white")
    font = ImageFont.truetype("/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc", 60, index=1)
    ImageDraw.Draw(image).text((20, 6), sample, font=font, fill="black")
    buf = io.BytesIO()
    image.save(buf, format="PNG")
    text = subprocess.check_output(
        ["tesseract", "stdin", "stdout", "--tessdata-dir", str(Path(os.environ["HOME"]).parent),
         "-l", "kor", "--psm", "7"],
        input=buf.getvalue(),
    ).decode()
    ocr = PaddleOCR(
        text_detection_model_name="PP-OCRv5_mobile_det",
        text_recognition_model_name="korean_PP-OCRv5_mobile_rec",
        use_doc_orientation_classify=False,
        use_doc_unwarping=False,
        use_textline_orientation=False,
        device="cpu", enable_mkldnn=False, cpu_threads=2,
    )
    lines = ocr.predict(np.asarray(image).copy())[0]["rec_texts"]
    for engine, result in (("Tesseract", text), ("PaddleOCR", "".join(lines))):
        if "".join(sample.split()) not in "".join(result.split()):
            raise SystemExit(f"{engine} Korean check failed")
        print(f"{engine} Korean OK")


if __name__ == "__main__":
    main()
