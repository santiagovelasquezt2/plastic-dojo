"""Blender --background --factory-startup --python-exit-code 1 --python build.py -- [fighters props arena previews title]"""
import sys
from pathlib import Path
sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).resolve().parent))
from forms import reset
reset()
args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
for group in ('fighters','props','arena','previews','title'):
    if not args or group in args:
        __import__(group).build()
