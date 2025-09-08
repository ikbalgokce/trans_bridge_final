import { NodeIO } from "@gltf-transform/core";
import { join } from "@gltf-transform/functions";

const args = process.argv.slice(2);

if (args.length < 3) {
    console.error("Kullanım: node combine.mjs input1.glb input2.glb ... output.glb");
    process.exit(1);
}

const inputFiles = args.slice(0, -1);
const outputFile = args[args.length - 1];

const io = new NodeIO();

try {
    // İlk dosyayı oku (async!)
    let baseDoc = await io.read(inputFiles[0]);

    // Sonraki dosyaları sırayla birleştir
    for (let i = 1; i < inputFiles.length; i++) {
        const nextDoc = await io.read(inputFiles[i]);
        await baseDoc.transform(join(nextDoc));
    }

    // Çıktıyı yaz
    await io.write(outputFile, baseDoc);
    console.log(`✅ Başarıyla birleştirildi: ${outputFile}`);
} catch (err) {
    console.error("❌ Hata:", err);
}