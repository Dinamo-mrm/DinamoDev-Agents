import sys
from PIL import Image, ImageOps, ImageEnhance

def main():
    if len(sys.argv)<2: raise SystemExit('Uso: python scripts/prep_photo.py source-photo.jpg')
    im=Image.open(sys.argv[1]).convert('RGB')
    im=ImageOps.fit(im,(800,800),method=Image.Resampling.LANCZOS)
    im=ImageEnhance.Contrast(im).enhance(1.6)
    im=ImageEnhance.Sharpness(im).enhance(1.4)
    gray=ImageOps.grayscale(im)
    bg=Image.new('L',gray.size,255); bg.paste(gray)
    bg.save('source-prepped.png')
    print('Created source-prepped.png')
if __name__=='__main__':main()
