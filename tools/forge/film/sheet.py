import sys; from PIL import Image
n=sys.argv[2:]; im=[Image.open(f'/tmp/film/v_{k}.png').convert('RGB') for k in n]; s=Image.new('RGB',(900*2,900*((len(n)+1)//2))); [s.paste(i,(k%2*900,k//2*900)) for k,i in enumerate(im)]; s.save(sys.argv[1])
