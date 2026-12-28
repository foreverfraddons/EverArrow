import struct
def chunks(d):
    i=0
    while i+8<=len(d):
        t=d[i:i+4][::-1].decode('latin1'); n=struct.unpack_from('<I',d,i+4)[0]; yield t,d[i+8:i+8+n]; i+=8+n
