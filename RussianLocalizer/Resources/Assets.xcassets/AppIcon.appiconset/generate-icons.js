const sharp = require('sharp');
const fs = require('fs');
const path = require('path');

const inputSvg = path.join(__dirname, 'icon-base.svg');
const outputDir = __dirname;

// All required icon sizes for iOS, iPadOS, and macOS
const iconSizes = [
  // iPhone
  { name: 'Icon-20@2x.png', width: 40, height: 40 },
  { name: 'Icon-20@3x.png', width: 60, height: 60 },
  { name: 'Icon-29@2x.png', width: 58, height: 58 },
  { name: 'Icon-29@3x.png', width: 87, height: 87 },
  { name: 'Icon-40@2x.png', width: 80, height: 80 },
  { name: 'Icon-40@3x.png', width: 120, height: 120 },
  { name: 'Icon-60@2x.png', width: 120, height: 120 },
  { name: 'Icon-60@3x.png', width: 180, height: 180 },
  // iPad
  { name: 'Icon-20@1x.png', width: 20, height: 20 },
  { name: 'Icon-20@2x.png', width: 40, height: 40 }, // duplicate size, but different filename
  { name: 'Icon-29@1x.png', width: 29, height: 29 },
  { name: 'Icon-29@2x.png', width: 58, height: 58 }, // duplicate size
  { name: 'Icon-40@1x.png', width: 40, height: 40 }, // duplicate size
  { name: 'Icon-40@2x.png', width: 80, height: 80 }, // duplicate size
  { name: 'Icon-76@1x.png', width: 76, height: 76 },
  { name: 'Icon-76@2x.png', width: 152, height: 152 },
  { name: 'Icon-83.5@2x.png', width: 167, height: 167 },
  // App Store
  { name: 'Icon-1024.png', width: 1024, height: 1024 },
  // Mac
  { name: 'Icon-16.png', width: 16, height: 16 },
  { name: 'Icon-32.png', width: 32, height: 32 },
  { name: 'Icon-64.png', width: 64, height: 64 },
  { name: 'Icon-128.png', width: 128, height: 128 },
  { name: 'Icon-256.png', width: 256, height: 256 },
  { name: 'Icon-512.png', width: 512, height: 512 },
  { name: 'Icon-1024@2x.png', width: 1024, height: 1024 }, // Mac 1024 (same as App Store)
];

async function generateIcons() {
  console.log('Generating app icons from SVG...');
  
  // Read SVG buffer once
  const svgBuffer = fs.readFileSync(inputSvg);
  
  for (const icon of iconSizes) {
    const outputPath = path.join(outputDir, icon.name);
    
    try {
      await sharp(svgBuffer, { density: 300 })
        .resize(icon.width, icon.height, {
          fit: 'fill',
          background: { r: 255, g: 255, b: 255, alpha: 0 }
        })
        .png({ compressionLevel: 9 })
        .toFile(outputPath);
      
      console.log(`✓ Generated ${icon.name} (${icon.width}x${icon.height})`);
    } catch (error) {
      console.error(`✗ Failed to generate ${icon.name}:`, error.message);
    }
  }
  
  console.log('\nAll icons generated successfully!');
}

generateIcons().catch(console.error);