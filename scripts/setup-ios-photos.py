#!/usr/bin/env python3
import plistlib
from pathlib import Path

path = Path(__file__).resolve().parents[1] / 'app/ios/Runner/Info.plist'
with path.open('rb') as file:
    data = plistlib.load(file)
data['NSPhotoLibraryUsageDescription'] = 'Choose a photo for your wish. / Vyberte fotografii pro své přání.'
with path.open('wb') as file:
    plistlib.dump(data, file, sort_keys=False)
