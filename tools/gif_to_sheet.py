"""python gif_to_sheet.py in.gif out.png [columns]   (needs Pillow)"""
import sys
from PIL import Image

gif = Image.open(sys.argv[1])
cols = int(sys.argv[3]) if len(sys.argv) > 3 else 4
w, h = gif.size
sheet = Image.new("RGBA", (w * cols, h * ((gif.n_frames + cols - 1) // cols)))
for i in range(gif.n_frames):
    gif.seek(i)
    sheet.paste(gif.convert("RGBA"), ((i % cols) * w, (i // cols) * h))
sheet.save(sys.argv[2])
