"""Bundle only public Firebase client settings; reject incomplete release config."""
import argparse
import os
from pathlib import Path

PUBLIC_KEYS = (
    'API_BASE_URL', 'WEB_BASE_URL', 'FIREBASE_API_KEY', 'FIREBASE_AUTH_DOMAIN',
    'FIREBASE_PROJECT_ID', 'FIREBASE_MESSAGING_SENDER_ID', 'FIREBASE_STORAGE_BUCKET',
    'FIREBASE_WEB_APP_ID', 'FIREBASE_ANDROID_APP_ID', 'FIREBASE_IOS_APP_ID',
    'FIREBASE_ANDROID_API_KEY', 'FIREBASE_IOS_API_KEY',
    'GOOGLE_WEB_CLIENT_ID', 'GOOGLE_IOS_CLIENT_ID',
)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--target', choices=('web', 'android', 'ios'), required=True)
    parser.add_argument('--allow-placeholders', action='store_true')
    args = parser.parse_args()
    values = {key: os.environ.get(key, '').strip() for key in PUBLIC_KEYS}
    platform_key = f'FIREBASE_{args.target.upper()}_API_KEY'
    api_key = platform_key if values.get(platform_key) else 'FIREBASE_API_KEY'
    required = ['API_BASE_URL', api_key, 'FIREBASE_PROJECT_ID',
                'FIREBASE_MESSAGING_SENDER_ID', f'FIREBASE_{args.target.upper()}_APP_ID']
    if args.target == 'web':
        required.append('FIREBASE_AUTH_DOMAIN')
    else:
        required.append('GOOGLE_WEB_CLIENT_ID')
    if args.target == 'ios':
        required.append('GOOGLE_IOS_CLIENT_ID')
    missing = [key for key in required if not values[key] or values[key].startswith('YOUR_')]
    if missing and not args.allow_placeholders:
        raise SystemExit('Configure GitHub public variables: ' + ', '.join(missing))
    if args.allow_placeholders:
        for line in Path('.env.example').read_text().splitlines():
            key, sep, value = line.partition('=')
            if sep and key in values and not values[key]:
                values[key] = value
    if any('\n' in value or '\r' in value for value in values.values()):
        raise SystemExit('Public config values must each fit on one line')
    Path('.env').write_text(''.join(f'{key}={value}\n' for key, value in values.items()))


if __name__ == '__main__':
    main()
