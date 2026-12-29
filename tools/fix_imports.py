"""Sets GPU compression and mipmaps on the textures used in 3D. Run after adding textures, then import again."""
import glob, re, os
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
for p in glob.glob('assets/tex/*.import') + glob.glob('assets/water/*.import') + glob.glob('assets/flora/*.import') + glob.glob('assets/people/*.import'):
    s = open(p).read()
    if 'importer="texture"' not in s: continue
    s = s.replace('compress/mode=0', 'compress/mode=2').replace('mipmaps/generate=false', 'mipmaps/generate=true')
    if '_nor' in p: s = s.replace('compress/normal_map=0', 'compress/normal_map=1' if 'ripples' not in p else 'compress/normal_map=2')
    if 'noise' in p or 'leaves' in p or 'ripples' in p: s = s.replace('compress/high_quality=false', 'compress/high_quality=true')
    s = s.replace('detect_3d/compress_to=1', 'detect_3d/compress_to=0'); open(p, 'w').write(s)
