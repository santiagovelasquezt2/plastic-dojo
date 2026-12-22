"""Check the uncompressed glTF buffers produced by the Blender build."""
import json
import struct
import numpy as np


def check_export(path):
    data = path.read_bytes()
    magic, version, size, json_bytes = struct.unpack_from('<4sIII', data)
    assert (magic, version, size) == (b'glTF', 2, len(data)), path
    end = 20 + json_bytes
    gltf = json.loads(data[20:end])
    binary = memoryview(data)[end+8:]
    if path.stem == 'head':
        image = gltf['images'][0]
        assert image['mimeType'] == 'image/png' and 'uri' not in image
        offset = gltf['bufferViews'][image['bufferView']].get('byteOffset', 0)
        assert binary[offset:offset+8] == b'\x89PNG\r\n\x1a\n', path

    def read(index, width):
        acc = gltf['accessors'][index]
        view = gltf['bufferViews'][acc['bufferView']]
        dtype = np.dtype({5121:'u1', 5123:'<u2', 5125:'<u4', 5126:'<f4'}[acc['componentType']])
        start = view.get('byteOffset', 0) + acc.get('byteOffset', 0)
        stride = view.get('byteStride', width * dtype.itemsize)
        return np.ndarray((acc['count'], width), dtype, binary, start, (stride, dtype.itemsize))

    count = 0
    for mesh in gltf['meshes']:
        for surface in mesh['primitives']:
            attributes = surface['attributes']
            indices = read(surface['indices'], 1).reshape((-1, 3))
            points = read(attributes['POSITION'], 3).astype('float64')
            normals = read(attributes['NORMAL'], 3).astype('float64')
            assert np.isfinite(points).all() and np.isfinite(normals).all(), mesh['name']
            assert np.allclose(np.linalg.norm(normals, axis=1), 1, atol=.001), mesh['name']
            a, b, c = points[indices].transpose((1, 0, 2))
            cross = np.cross(b-a, c-a)
            areas = np.linalg.norm(cross, axis=1)
            alignment = (normals[indices].mean(axis=1) * cross).sum(axis=1)
            assert (areas > 1e-14).all(), (mesh['name'], 'collapsed triangle')
            assert (alignment >= -areas*.001).all(), (mesh['name'], 'inverted normal')
            count += len(indices)
    print(f'Checked {count} triangles in {path.name}')
