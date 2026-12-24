import sys
from PIL import Image
r=Image.open(sys.argv[1]).convert('RGB'); o=Image.open(sys.argv[2]).convert('RGB').resize(r.size, Image.LANCZOS)
w=Image.new('RGB',(r.width*2+4,r.height),(255,0,255)); w.paste(r,(0,0)); w.paste(o,(r.width+4,0)); w.save(sys.argv[3])
