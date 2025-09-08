import whisper
import os

def test_whisper():
    print("🔍 Whisper modeli test ediliyor...")
    
    # Model yükle
    try:
        model = whisper.load_model("base")
        print("✅ Whisper modeli başarıyla yüklendi!")
    except Exception as e:
        print(f"❌ Whisper modeli yüklenemedi: {e}")
        return
    
    # Test dosyası var mı kontrol et
    test_file = "test_audio.wav"  # Bu dosyayı manuel olarak ekleyeceksin
    if not os.path.exists(test_file):
        print(f"❌ Test dosyası bulunamadı: {test_file}")
        print("📝 Lütfen 'test_audio.wav' adında bir ses dosyası ekleyin.")
        return
    
    # Dosya boyutunu kontrol et
    file_size = os.path.getsize(test_file)
    print(f"📊 Test dosyası boyutu: {file_size} bytes")
    
    if file_size == 0:
        print("❌ Test dosyası boş!")
        return
    
    # Whisper ile test et
    try:
        print("🎤 Whisper ile ses çözümleme başlıyor...")
        result = model.transcribe(test_file)
        text = result["text"]
        print(f"✅ Whisper sonucu: '{text}'")
        
        if text.strip():
            print("🎉 Whisper başarıyla çalışıyor!")
        else:
            print("⚠️ Whisper boş sonuç döndürdü.")
            
    except Exception as e:
        print(f"❌ Whisper hatası: {e}")

if __name__ == "__main__":
    test_whisper()
