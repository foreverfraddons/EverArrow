G={}
for l in open('/tmp/reach98.txt'):
    x,y,a,d,z=l.split(); G[(round((17066.66-float(x))/33.333-.5),round((17066.66-float(y))/33.333-.5))]=(a,d,z)
xs=[k[0] for k in G];ys=[k[1] for k in G]
S={'16732':'a','16877':'b','16878':'c','16879':'d','16880':'e'}
if __name__=='__main__':
    for r in range(min(xs),max(xs)+1): print(r,''.join((S[G[(r,c)][0]].upper() if G[(r,c)][1]!='-' else S[G[(r,c)][0]]) if (r,c) in G else '.' for c in range(min(ys),max(ys)+1)))
    import collections; print(collections.Counter((S[v[0]],v[1]!='-') for v in G.values()))
