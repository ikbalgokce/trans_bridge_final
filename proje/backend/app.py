from flask import Flask, request, jsonify, send_from_directory
from flask_cors import CORS
from gtts import gTTS
from pygltflib import GLTF2
from ultralytics import YOLO
import whisper

import base64
import cv2
import io
import subprocess
import os
import time
import numpy as np


# ----------------------------
# Flask Uygulamasını Başlat
# ----------------------------
app = Flask(__name__)
CORS(app)  # Geliştirme için tüm kökenlere izin ver


# ----------------------------
# Global Değişkenler ve Ayarlar
# ----------------------------
BASE_DIR = os.path.dirname(os.path.abspath(__file__))
ANIMATIONS_DIR = os.path.abspath(os.path.join(BASE_DIR, "..", "flutter", "assets", "avatar"))
SCENE_FILE = os.path.join(ANIMATIONS_DIR, "scene.glb")
detected_word_history = []
last_word_detection_time = 0.0
last_spoken_sentence = ""
CONFIDENCE_THRESHOLD = 0.4
SILENCE_THRESHOLD = 1.5
MIN_WORDS_FOR_SPEECH = 1

if not os.path.isdir(ANIMATIONS_DIR):
    os.makedirs(ANIMATIONS_DIR)
    print(f"✅ Animasyon klasörü oluşturuldu: {ANIMATIONS_DIR}")


# ----------------------------
# Model Yükleme
# ----------------------------
def load_models():
    """YOLO ve Whisper modellerini yükler."""
    yolo_model = None
    whisper_model = None
    try:
        yolo_model = YOLO('best.pt')
        print("✅ YOLO modeli başarıyla yüklendi.")
    except Exception as e:
        print(f"❌ YOLO modeli yüklenirken hata oluştu: {e}")

    try:
        whisper_model = whisper.load_model("base")
        print("✅ Whisper modeli başarıyla yüklendi.")
    except Exception as e:
        print(f"❌ Whisper modeli yüklenirken hata oluştu: {e}")
        
    return yolo_model, whisper_model

yolo_model, whisper_model = load_models()


# ----------------------------
# Kelime → GLB Eşleşmesi
# ----------------------------
WORD_TO_ANIMATION = {
    "merhaba": "wave.glb",
    "ben": "point_self.glb",
    "anne": "mother.glb",
    "baba": "father.glb",
    "yemek": "eat.glb",
    "dur": "stop.glb",
    "özür-dilemek": "apologize.glb",
    "içmek": "drink.glb",
    "ev": "house.glb",
    "telefon": "phone.glb",
    "tuvalet": "toilet.glb",
    "nasıl": "how.glb",
    "nerede": "where.glb",
    "kardeş": "sibling.glb",
    "arkadaş": "friend.glb",
    "iyi": "good.glb",
    "kötü": "bad.glb",
    "teşekkürler": "thank_you.glb",
    "evet": "yes.glb",
    "hayır": "no.glb",
    "tamam": "ok.glb",
}


# ----------------------------
# Yardımcı (Helper) Fonksiyonlar
# ----------------------------
BASE_DIR = os.path.dirname(os.path.abspath(__file__))
ANIMATIONS_DIR = os.path.abspath(os.path.join(BASE_DIR, "..", "flutter", "assets", "avatar"))

if not os.path.isdir(ANIMATIONS_DIR):
    print(f"❌ Animasyon klasörü bulunamadı: {ANIMATIONS_DIR}")
else:
    print(f"✅ Animasyon klasörü: {ANIMATIONS_DIR}")


def get_animation_duration(glb_path):
    """Verilen GLB dosyasının animasyon süresini hesaplar."""
    try:
        gltf = GLTF2().load(glb_path)
        if gltf.animations:
            max_time = 0
            for anim in gltf.animations:
                for sampler in anim.samplers:
                    if sampler.input is not None:
                        accessor = gltf.accessors[sampler.input]
                        if accessor.max:
                            max_time = max(max_time, accessor.max[0])
            return max_time
    except Exception as e:
        print(f"Animasyon süresi hesaplama hatası: {e}")
    return 0


def form_sentence(words):
    """Tespit edilen kelimelerden anlamlı bir cümle oluşturur."""
    words = [w.lower().strip() for w in words]
    if 'dur' in words:
        return "Lütfen dur."

    subjects = {'anne', 'baba', 'kardeş', 'arkadaş'}
    verbs = {'içmek', 'özür-dilemek', 'yemek'}

    subject_word = None
    verb_word = None
    other_words = []

    for w in words:
        if w in subjects and subject_word is None:
            subject_word = w
        elif w in verbs and verb_word is None:
            verb_word = w
        else:
            other_words.append(w)

    if subject_word and verb_word:
        formatted_verb = verb_word
        if verb_word == 'içmek':
            formatted_verb = 'içiyor'
        elif verb_word == 'özür-dilemek':
            formatted_verb = 'özür diliyor'
        elif verb_word == 'yemek':
            formatted_verb = 'yiyor'
        if other_words:
            return f"{subject_word.capitalize()} {' '.join(other_words)} {formatted_verb}."
        return f"{subject_word.capitalize()} {formatted_verb}."

    if 'nerede' in words:
        for w in words:
            if w in {'tuvalet', 'ev', 'telefon'}:
                return f"{w.capitalize()} nerede?"
        return "Nerede?"

    if 'nasıl' in words:
        for w in words:
            if w in {'ev', 'yemek', 'kötü', 'iyi'}:
                return f"{w.capitalize()} nasıl?"
        return "Nasıl?"

    seen = set()
    unique_words_ordered = []
    for word in words:
        if word not in seen:
            unique_words_ordered.append(word)
            seen.add(word)
    return " ".join(unique_words_ordered).capitalize() + "."


def _find_animations_with_durations(text: str):
    """Metindeki kelimelere karşılık gelen animasyonları bulur ve sürelerini ekler."""
    words = [w.lower().strip() for w in text.split() if w]
    results = []
    if not os.path.isdir(ANIMATIONS_DIR):
        return results
    files = os.listdir(ANIMATIONS_DIR)
    lower_to_actual = {f.lower(): f for f in files}

    for word in words:
        glb_filename = WORD_TO_ANIMATION.get(word)
        if glb_filename and glb_filename.lower() in lower_to_actual:
            actual_filename = lower_to_actual[glb_filename.lower()]
            full_path = os.path.join(ANIMATIONS_DIR, actual_filename)
            duration = get_animation_duration(full_path) or 0
            results.append({
                "name": word,
                "file": actual_filename,
                "duration": float(duration),
                "url": f"/animations/{actual_filename}",
            })
    return results

def generate_scene_glb(words):
    """combine.mjs kullanarak scene.glb dosyasını oluşturur"""
    glb_files = []
    for word in words:
        file_name = WORD_TO_ANIMATION.get(word.lower())
        if file_name:
            full_path = os.path.join(ANIMATIONS_DIR, file_name)
            if os.path.exists(full_path):
                glb_files.append(full_path)

    if not glb_files:
        return False

    # combine.mjs ile GLB birleştirme
    try:
        cmd = ["node", "combine.mjs"] + glb_files + [SCENE_FILE]
        result = subprocess.run(cmd, capture_output=True, text=True)
        if result.returncode != 0:
            print(f"❌ combine.mjs hatası: {result.stderr}")
            return False
        print(f"✅ scene.glb başarıyla oluşturuldu: {SCENE_FILE}")
        return True
    except Exception as e:
        print(f"❌ scene.glb oluşturulamadı: {e}")
        return False




# ----------------------------
# Endpoint'ler
# ----------------------------
@app.route('/process_frame', methods=['POST'])
def process_frame():
    """Kameradan gelen görüntüyü işler, işaret dilini algılar ve metin/ses döndürür."""
    global detected_word_history, last_word_detection_time, last_spoken_sentence

    if yolo_model is None:
        return jsonify({'detected_text': 'YOLO modeli yüklenemedi.', 'audio_base64': None}), 500

    data = request.json
    if 'image' not in data:
        return jsonify({'detected_text': 'Resim verisi yok.', 'audio_base64': None}), 400

    current_time = time.time()
    current_detected_word = ""
    audio_base64 = None
    display_text = ""

    try:
        image_data = base64.b64decode(data['image'])
        np_arr = np.frombuffer(image_data, np.uint8)
        img = cv2.imdecode(np_arr, cv2.IMREAD_COLOR)
        if img is None:
            return jsonify({'detected_text': 'Resim çözümlenemedi.', 'audio_base64': None}), 400

        results = yolo_model(img, verbose=False)
        best_confidence = 0.0
        for r in results:
            boxes = r.boxes
            names = r.names
            for box in boxes:
                cls = int(box.cls[0])
                confidence = float(box.conf[0])
                if confidence > best_confidence and confidence >= CONFIDENCE_THRESHOLD:
                    best_confidence = confidence
                    current_detected_word = names[cls]

        if current_detected_word and \
           (not detected_word_history or detected_word_history[-1] != current_detected_word):
            detected_word_history.append(current_detected_word)
            last_word_detection_time = current_time
        elif current_detected_word and detected_word_history and detected_word_history[-1] == current_detected_word:
            last_word_detection_time = current_time

        if detected_word_history:
            display_text = " ".join(detected_word_history) + "..."

        if detected_word_history and \
           (current_time - last_word_detection_time > SILENCE_THRESHOLD or len(detected_word_history) >= 5):
            sentence_to_speak = form_sentence(detected_word_history)
            if sentence_to_speak != last_spoken_sentence and len(detected_word_history) >= MIN_WORDS_FOR_SPEECH:
                try:
                    tts = gTTS(text=sentence_to_speak, lang='tr')
                    audio_byte_stream = io.BytesIO()
                    tts.write_to_fp(audio_byte_stream)
                    audio_byte_stream.seek(0)
                    audio_base64 = base64.b64encode(audio_byte_stream.read()).decode('utf-8')
                    last_spoken_sentence = sentence_to_speak
                except Exception as e:
                    print(f"Ses oluşturulurken hata: {e}")
                finally:
                    detected_word_history = []
                    last_word_detection_time = 0.0
            else:
                detected_word_history = []
                last_word_detection_time = 0.0
        
        return jsonify({
            'detected_text': display_text,
            'audio_base64': audio_base64
        })

    except Exception as e:
        print(f"Genel hata: {e}")
        return jsonify({'detected_text': f'Hata: {str(e)}', 'audio_base64': None}), 500


@app.route("/process_audio", methods=["POST"])
def process_audio():
    """Ses dosyasını alır, Whisper ile metne çevirir ve animasyon listesi döndürür."""
    if whisper_model is None:
        return jsonify({"error": "Whisper modeli yüklenemedi. Sunucu hatası."}), 500
    
    if "audio" not in request.files:
        return jsonify({"error": "Ses dosyası sağlanmadı."}), 400

    audio_file = request.files["audio"]
    audio_path = "temp_input.mp3"
    audio_file.save(audio_path)
    
    file_size = os.path.getsize(audio_path)
    print(f"🔍 Backend: Kaydedilen dosya boyutu: {file_size} bytes")
    
    if file_size == 0:
        print("❌ Backend: Ses dosyası boş!")
        os.remove(audio_path)
        return jsonify({"error": "Ses dosyası boş!"}), 400

    print(f"📁 Backend: Dosya yolu: {audio_path}")
    print(f"📊 Backend: Dosya boyutu: {file_size} bytes")
    
    try:
        print("🎤 Whisper ile ses çözümleme başlıyor...")
        result = whisper_model.transcribe(audio_path)
        text = result["text"].strip().lower()
        print(f"DEBUG: Whisper sonucu: '{text}'")
        
        if not text.strip():
            print("⚠️ Whisper boş sonuç döndürdü.")
            return jsonify({"text": "Ses algılanamadı veya çok kısa."})
        
        print("✅ Whisper başarılı!")
        
        animations_list = _find_animations_with_durations(text)
        print(f"DEBUG: Bulunan animasyonlar: {animations_list}")
        
        return jsonify({
            "text": text,
            "animations": animations_list,
        })
    except Exception as e:
        print(f"❌ Whisper hatası: {e}")
        return jsonify({"error": f"Whisper hatası: {str(e)}", "animations": []}), 500
    finally:
        if os.path.exists(audio_path):
            os.remove(audio_path)


@app.route("/animations/<path:filename>")
def serve_animation(filename):
    """Statik animasyon dosyalarını sunar."""
    return send_from_directory(ANIMATIONS_DIR, filename, mimetype="model/gltf-binary")


@app.route("/process", methods=["POST"])
def process_text():
    """Metin alır ve karşılık gelen animasyon listesini döndürür."""
    data = request.get_json() or {}
    text = data.get("text", "").strip()
    if not text:
        return jsonify({"error": "Metin boş"}), 400
    animations = _find_animations_with_durations(text)
    if not animations:
        return jsonify({"error": "Hiçbir animasyon bulunamadı"}), 404
    return jsonify({"text": text, "animations": animations})


# ----------------------------
# Main
# ----------------------------
if __name__ == "__main__":
    app.run(debug=True, host="0.0.0.0", port=5000)