import sys, os, re, torch
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from rrdbnet import RRDBNet
W = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'weights')

FALLBACK = {
    'RealESRGAN_x4.pth': 'RealESRGAN_x4.pth',
}

def load_model(path_or_name, device=None):
    """Load an RRDBNet (ESRGAN / Real-ESRGAN) checkpoint, either naming style."""
    dev = device or ('mps' if torch.backends.mps.is_available() else 'cpu')
    name = os.path.basename(path_or_name)
    wf = path_or_name if os.path.exists(path_or_name) else os.path.join(W, name)
    sd = torch.load(wf, map_location='cpu')
    for k in ('params_ema', 'params', 'state_dict'):
        if isinstance(sd.get(k), dict):
            sd = sd[k]; break
    if any(k.startswith('model.0.') for k in sd):
        # ESRGAN (basicsr / RRDB_ESRGAN_x4) key layout -> our RRDBNet names
        conv_first = sd['model.0.weight'].shape
        nfeat, nin = conv_first[0], conv_first[1]
        sub_idx = sorted({int(re.match(r'model\.1\.sub\.(\d+)\.', k).group(1))
                          for k in sd if k.startswith('model.1.sub.')})
        # the last sub index is conv_body (a bare Conv2d weight+bias, no '.conv' children)
        body_idx = [i for i in sub_idx if ('model.1.sub.%d.weight' % i) in sd]
        nblocks = max(body_idx)
        net = RRDBNet(num_in_ch=nin, num_out_ch=3, num_feat=nfeat,
                      num_block=nblocks, num_grow_ch=32, scale=4)
        tail = nblocks  # sub index used for conv_body
        src = {}
        for k, v in sd.items():
            nk = k
            if nk.startswith('model.1.sub.%d.' % tail):
                nk = nk.replace('model.1.sub.%d.' % tail, 'conv_body.', 1)
            elif nk.startswith('model.1.sub.'):
                nk = nk.replace('model.1.sub.', 'body.', 1)
            for a, b in (('model.0.', 'conv_first.'), ('model.3.', 'conv_up1.'),
                         ('model.6.', 'conv_up2.'), ('model.8.', 'conv_hr.'),
                         ('model.10.', 'conv_last.')):
                if nk.startswith(a):
                    nk = nk.replace(a, b, 1)
                    break
            nk = nk.replace('.RDB1.', '.rdb1.').replace('.RDB2.', '.rdb2.').replace('.RDB3.', '.rdb3.')
            for i in range(1, 6):
                nk = nk.replace('conv%d.0.' % i, 'conv%d.' % i)
            src[nk] = v
        tgt = net.state_dict()
        missing = sorted(set(tgt) - set(src))
        if missing:
            raise KeyError('unmapped keys: %s' % missing[:8])
        net.load_state_dict({k: src[k] for k in tgt}, strict=True)
    else:
        nblocks = 1 + max(int(k.split('.')[1]) for k in sd if k.startswith('body.'))
        nfeat = sd['conv_first.weight'].shape[0]
        net = RRDBNet(num_in_ch=sd['conv_first.weight'].shape[1], num_out_ch=3,
                      num_feat=nfeat, num_block=nblocks, num_grow_ch=32, scale=4)
        net.load_state_dict(sd, strict=True)
    net.eval().to(dev)
    return net, dev
