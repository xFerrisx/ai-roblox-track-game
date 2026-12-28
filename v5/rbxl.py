import sys, struct, compression.zstd, os, re

def read_chunks(path):
    data = open(path,'rb').read()
    header = data[:32]
    pos = 32
    chunks = []
    while pos < len(data):
        name = data[pos:pos+4]
        if name == b'END\x00':
            chunks.append((name, None, None, None, data[pos:]))
            break
        clen, ulen, res = struct.unpack('<III', data[pos+4:pos+16])
        blob = data[pos+16:pos+16+clen]
        chunks.append((name, clen, ulen, res, blob))
        pos += 16 + clen
    return header, chunks

def get_blob(blob, ulen, clen):
    if clen != ulen and blob[:4] == b'\x28\xb5\x2f\xfd':
        return compression.zstd.decompress(blob)
    return blob

def pack_chunk(name, clen, ulen, res, blob):
    return name + struct.pack('<III', clen, ulen, res) + blob

def write_file(path, header, chunks):
    out = bytearray(header)
    for name, clen, ulen, res, blob in chunks:
        if name == b'END\x00':
            out += blob
        else:
            out += pack_chunk(name, clen, ulen, res, blob)
    open(path,'wb').write(out)

def extract_scripts(path, outdir):
    header, chunks = read_chunks(path)
    os.makedirs(outdir, exist_ok=True)
    for i,(name, clen, ulen, res, blob) in enumerate(chunks):
        if name != b'PROP': continue
        raw = get_blob(blob, ulen, clen)
        if b'Source' not in raw: continue
        found = None
        start = 0
        while True:
            idx = raw.find(b'Source', start)
            if idx < 0: break
            if idx+11 <= len(raw) and raw[idx+6] == 0x01:
                ln = struct.unpack('<I', raw[idx+7:idx+11])[0]
                if idx+11+ln <= len(raw):
                    s = raw[idx+11:idx+11+ln]
                    if b'Racing Tycoon v3' in s:
                        found = (idx, ln, s)
                        break
            start = idx+1
        if found:
            idx, ln, s = found
            which = None
            for nm in [b'RacingTycoonClient', b'RacingTycoonShared', b'RacingTycoonServer']:
                if nm in raw:
                    which = nm.decode(); break
            print('chunk', i, 'name', which, 'sourcelen', ln, 'line1', s.split(b'\n')[0][:70])
            open(os.path.join(outdir, f'chunk{i}_{which or "unknown"}.luau'),'wb').write(s)

if __name__ == '__main__':
    extract_scripts(sys.argv[1], sys.argv[2])
