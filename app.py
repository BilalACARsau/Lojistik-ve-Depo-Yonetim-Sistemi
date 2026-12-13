"""Lojistik ve Depo Yönetim Sistemi - Streamlit arayüzü"""
import os

import psycopg2
from psycopg2.extras import RealDictCursor
import streamlit as st

st.set_page_config(page_title="Lojistik ve Depo Yönetimi", layout="wide")
st.title("Lojistik ve Depo Yönetim Sistemi")

# Şifre koda yazılmaz; kenar çubuğundan girilir (GitHub'a sızmaz)
with st.sidebar:
    st.header("Veritabanı bağlantısı")
    AYAR = {
        "host": st.text_input("Sunucu", os.getenv("PGHOST", "localhost")),
        "port": st.text_input("Port", os.getenv("PGPORT", "5432")),
        "dbname": st.text_input("Veritabanı", "lojistik_db"),
        "user": st.text_input("Kullanıcı", os.getenv("PGUSER", "postgres")),
        "password": st.text_input("Şifre", os.getenv("PGPASSWORD", ""), type="password"),
    }


def calistir(sql, params=None):
    """Sorguyu çalıştırır; başarılıysa commit, hata olursa rollback yapar."""
    conn = psycopg2.connect(**AYAR)
    try:
        with conn, conn.cursor(cursor_factory=RealDictCursor) as cur:
            cur.execute(sql, params)
            return cur.fetchall() if cur.description else []
    finally:
        conn.close()


def islem(sql, params, mesaj):
    """Veri değiştiren işlemler: sonucu gösterir ve sayfayı yeniler."""
    try:
        calistir(sql, params)
    except psycopg2.Error as e:
        st.error(e.diag.message_primary or str(e))
        return
    st.session_state["mesaj"] = mesaj
    st.rerun()


def sec(etiket, satirlar, anahtar, yazi, key):
    """Listeden kayıt seçtirir, seçilen satırı döndürür."""
    kayitlar = {s[anahtar]: s for s in satirlar}
    secim = st.selectbox(etiket, list(kayitlar), format_func=lambda i: yazi(kayitlar[i]), key=key)
    return kayitlar.get(secim)


if "mesaj" in st.session_state:
    st.success(st.session_state.pop("mesaj"))

try:
    depolar = calistir("""SELECT depo_id, depo_adi, fn_depo_doluluk_orani(depo_id) AS oran
                          FROM depo ORDER BY depo_id""")
except psycopg2.Error as e:
    st.warning("Bağlantı kurulamadı. Kenar çubuğundaki bilgileri kontrol edin.")
    st.code(str(e))
    st.stop()

if depolar:
    for kolon, d in zip(st.columns(len(depolar)), depolar):
        kolon.metric(d["depo_adi"], f"%{d['oran']} dolu")

arama, ekleme, guncelleme, silme = st.tabs(["Arama", "Ekleme", "Güncelleme", "Silme"])

# ---------------- ARAMA ----------------
with arama:
    kelime = st.text_input("Ürün adı veya kodu")
    st.dataframe(calistir("SELECT * FROM fn_urun_ara(%s)", (kelime,)),
                 width="stretch", hide_index=True)

# ---------------- EKLEME ----------------
with ekleme:
    st.subheader("Yeni sevkiyat")
    musteri = sec("Müşteri", calistir("SELECT kullanici_id, firma_adi FROM musteri ORDER BY 1"),
                  "kullanici_id", lambda s: s["firma_adi"], "musteri")
    depo = sec("Çıkış deposu", depolar, "depo_id", lambda s: s["depo_adi"], "depo")
    arac = sec("Araç (yalnızca müsait)",
               calistir("SELECT arac_id, plaka, arac_tipi FROM arac WHERE durum = 'Müsait' ORDER BY 1"),
               "arac_id", lambda s: f"{s['plaka']} - {s['arac_tipi']}", "arac")
    stoklar = calistir("""
        SELECT s.stok_id, s.urun_id, s.raf_id, s.miktar, u.urun_adi, r.raf_kodu
        FROM stok s
        JOIN urun u ON u.urun_id = s.urun_id
        JOIN raf r ON r.raf_id = s.raf_id
        JOIN depo_bolgesi b ON b.bolge_id = r.bolge_id
        WHERE b.depo_id = %s AND s.miktar > 0
        ORDER BY u.urun_adi""", (depo["depo_id"] if depo else None,))
    stok = sec("Ürün / raf", stoklar, "stok_id",
               lambda s: f"{s['urun_adi']} | raf {s['raf_kodu']} | {s['miktar']} adet", "sevk_stok")
    adet = st.number_input("Adet", min_value=1, step=1)
    if st.button("Sevkiyat oluştur", disabled=not (musteri and arac and stok)):
        islem("CALL sp_sevkiyat_olustur(%s, %s, %s, %s, %s, %s)",
              (musteri["kullanici_id"], depo["depo_id"], arac["arac_id"],
               stok["urun_id"], stok["raf_id"], adet),
              "Sevkiyat oluşturuldu.")

    st.divider()
    st.subheader("Yeni ürün")
    kategori = sec("Kategori", calistir("SELECT * FROM kategori ORDER BY 1"),
                   "kategori_id", lambda s: s["kategori_adi"], "kategori")
    raf = sec("Raf", calistir("""
        SELECT r.raf_id, r.raf_kodu, d.depo_adi, b.bolge_kodu FROM raf r
        JOIN depo_bolgesi b ON b.bolge_id = r.bolge_id
        JOIN depo d ON d.depo_id = b.depo_id ORDER BY d.depo_id, r.raf_kodu"""),
        "raf_id", lambda s: f"{s['depo_adi']} / {s['bolge_kodu']} / {s['raf_kodu']}", "yeni_raf")
    kod = st.text_input("Ürün kodu")
    ad = st.text_input("Ürün adı")
    agirlik = st.number_input("Birim ağırlık (kg)", min_value=0.01, value=1.0)
    hacim = st.number_input("Birim hacim (m³)", min_value=0.0001, value=0.01, format="%.4f")
    fiyat = st.number_input("Birim fiyat (TL)", min_value=0.0, value=100.0)
    ilk = st.number_input("Başlangıç stoku", min_value=0, value=10, step=1)
    if st.button("Ürün ekle", disabled=not (kategori and raf)):
        if not kod.strip() or not ad.strip():
            st.error("Ürün kodu ve adı boş olamaz.")
        else:
            islem("""
                WITH yeni AS (
                    INSERT INTO urun (kategori_id, urun_kodu, urun_adi,
                                      birim_agirlik, birim_hacim_m3, birim_fiyat)
                    VALUES (%s, %s, %s, %s, %s, %s) RETURNING urun_id)
                INSERT INTO stok (urun_id, raf_id, miktar)
                SELECT urun_id, %s, %s FROM yeni""",
                  (kategori["kategori_id"], kod.strip(), ad.strip(), agirlik, hacim, fiyat,
                   raf["raf_id"], ilk),
                  "Ürün ve stok kaydı eklendi.")

# ---------------- GÜNCELLEME ----------------
with guncelleme:
    satirlar = calistir("SELECT * FROM fn_urun_ara('') WHERE raf_id IS NOT NULL")
    for s in satirlar:
        s["anahtar"] = f"{s['urun_id']}-{s['raf_id']}"
    kayit = sec("Stok kaydı", satirlar, "anahtar",
                lambda s: f"{s['urun_adi']} | {s['depo_adi']} / {s['raf_kodu']} | {s['miktar']} adet",
                "guncel_stok")
    yeni = st.number_input("Yeni miktar", min_value=0, step=1,
                           value=kayit["miktar"] if kayit else 0,
                           key=f"yeni_{kayit['anahtar']}_{kayit['miktar']}" if kayit else "yeni_bos")
    if st.button("Stoku güncelle", disabled=not kayit):
        islem("CALL sp_stok_guncelle(%s, %s, %s)",
              (kayit["urun_id"], kayit["raf_id"], yeni), "Stok güncellendi.")

    st.divider()
    st.subheader("Sevkiyat iptali")
    iptal = sec("İptal edilecek sevkiyat", calistir("""
        SELECT s.sevkiyat_id, m.firma_adi, s.durum FROM sevkiyat s
        JOIN musteri m ON m.kullanici_id = s.musteri_id
        WHERE s.durum IN ('Hazırlanıyor', 'Yolda') ORDER BY 1"""),
        "sevkiyat_id",
        lambda s: f"#{s['sevkiyat_id']} - {s['firma_adi']} - {s['durum']}", "iptal")
    if st.button("Sevkiyatı iptal et", disabled=not iptal):
        islem("UPDATE sevkiyat SET durum = 'İptal' WHERE sevkiyat_id = %s",
              (iptal["sevkiyat_id"],), "Sevkiyat iptal edildi, stok geri eklendi.")

# ---------------- SİLME ----------------
with silme:
    st.caption("Yalnızca 'Hazırlanıyor' durumundaki sevkiyatlar silinebilir. "
               "Silinince stok geri eklenir ve araç müsait olur.")
    sevk = sec("Sevkiyat", calistir("""
        SELECT s.sevkiyat_id, m.firma_adi, s.toplam_tutar FROM sevkiyat s
        JOIN musteri m ON m.kullanici_id = s.musteri_id
        WHERE s.durum = 'Hazırlanıyor' ORDER BY 1"""),
        "sevkiyat_id",
        lambda s: f"#{s['sevkiyat_id']} - {s['firma_adi']} - {s['toplam_tutar']} TL", "sil")
    onay = st.checkbox("Silmeyi onaylıyorum")
    if st.button("Sevkiyatı sil", disabled=not (sevk and onay)):
        islem("DELETE FROM sevkiyat WHERE sevkiyat_id = %s AND durum = 'Hazırlanıyor'",
              (sevk["sevkiyat_id"],), "Sevkiyat silindi.")

# ---------------- TETİKLEYİCİ ÇIKTILARI ----------------
st.divider()
st.subheader("Sevkiyatlar")
st.dataframe(calistir("""SELECT s.sevkiyat_id, m.firma_adi, a.plaka, a.durum AS arac_durumu,
                                s.durum, s.toplam_tutar
                         FROM sevkiyat s
                         JOIN musteri m ON m.kullanici_id = s.musteri_id
                         JOIN arac a ON a.arac_id = s.arac_id
                         ORDER BY s.sevkiyat_id DESC"""),
             width="stretch", hide_index=True)
st.subheader("Son stok hareketleri")
st.dataframe(calistir("""SELECT l.log_id, u.urun_adi, l.raf_id, l.islem_tipi, l.miktar,
                                l.aciklama, l.islem_tarihi
                         FROM stok_hareket_log l JOIN urun u ON u.urun_id = l.urun_id
                         ORDER BY l.log_id DESC LIMIT 10"""),
             width="stretch", hide_index=True)