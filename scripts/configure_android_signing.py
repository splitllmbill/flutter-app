"""Restore CI signing material from secrets without printing it."""
import base64
import os
from pathlib import Path


def escape(value):
    raw = value.encode('utf-16-be')
    return ''.join('\\u%04x' % int.from_bytes(raw[i:i + 2], 'big')
                   for i in range(0, len(raw), 2))


def main():
    names = ['UPLOAD_KEYSTORE_BASE64', 'STORE_PASSWORD', 'KEY_PASSWORD', 'KEY_ALIAS']
    if any(not os.environ.get(name) for name in names):
        raise SystemExit('Configure all four Android upload-signing secrets')
    key = Path(os.environ['RUNNER_TEMP']) / 'upload-keystore.jks'
    key.write_bytes(base64.b64decode(os.environ['UPLOAD_KEYSTORE_BASE64'], validate=True))
    key.chmod(0o600)
    values = {
        'storeFile': str(key), 'storePassword': os.environ['STORE_PASSWORD'],
        'keyPassword': os.environ['KEY_PASSWORD'], 'keyAlias': os.environ['KEY_ALIAS'],
    }
    Path('android/key.properties').write_text(
        ''.join(f'{name}={escape(value)}\n' for name, value in values.items()),
        encoding='ascii',
    )


if __name__ == '__main__':
    main()
