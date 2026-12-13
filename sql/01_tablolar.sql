-- Lojistik ve Depo Yonetim Sistemi - 01: Tablolar

CREATE TABLE ulke (
    ulke_id   INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    ulke_adi  VARCHAR(100) NOT NULL UNIQUE
);

CREATE TABLE sehir (
    sehir_id  INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    ulke_id   INT NOT NULL REFERENCES ulke(ulke_id),
    sehir_adi VARCHAR(100) NOT NULL,
    UNIQUE (ulke_id, sehir_adi)
);

CREATE TABLE depo (
    depo_id     INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    sehir_id    INT NOT NULL REFERENCES sehir(sehir_id),
    depo_adi    VARCHAR(100) NOT NULL,
    kapasite_m3 NUMERIC(10,2) NOT NULL CHECK (kapasite_m3 > 0)
);

CREATE TABLE depo_bolgesi (
    bolge_id      INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    depo_id       INT NOT NULL REFERENCES depo(depo_id),
    bolge_kodu    VARCHAR(20) NOT NULL,
    sicaklik_tipi VARCHAR(30),
    UNIQUE (depo_id, bolge_kodu)
);

CREATE TABLE raf (
    raf_id       INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    bolge_id     INT NOT NULL REFERENCES depo_bolgesi(bolge_id),
    raf_kodu     VARCHAR(20) NOT NULL,
    maks_agirlik NUMERIC(10,2) CHECK (maks_agirlik > 0),
    UNIQUE (bolge_id, raf_kodu)
);


CREATE TABLE kullanici (
    kullanici_id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    ad           VARCHAR(50)  NOT NULL,
    soyad        VARCHAR(50)  NOT NULL,
    eposta       VARCHAR(100) NOT NULL UNIQUE,
    telefon      VARCHAR(20),
    kayit_tarihi TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);


CREATE TABLE personel (
    kullanici_id INT PRIMARY KEY REFERENCES kullanici(kullanici_id) ON DELETE CASCADE,
    depo_id      INT NOT NULL REFERENCES depo(depo_id),
    gorev        VARCHAR(50) NOT NULL,
    maas         NUMERIC(10,2) CHECK (maas >= 0)
);

CREATE TABLE musteri (
    kullanici_id INT PRIMARY KEY REFERENCES kullanici(kullanici_id) ON DELETE CASCADE,
    firma_adi    VARCHAR(150) NOT NULL,
    vergi_no     VARCHAR(20)  NOT NULL UNIQUE,
    adres        TEXT
);

CREATE TABLE kategori (
    kategori_id  INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    kategori_adi VARCHAR(100) NOT NULL UNIQUE
);

CREATE TABLE urun (
    urun_id        INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    kategori_id    INT NOT NULL REFERENCES kategori(kategori_id),
    urun_kodu      VARCHAR(30)  NOT NULL UNIQUE,
    urun_adi       VARCHAR(150) NOT NULL,
    birim_agirlik  NUMERIC(10,2) CHECK (birim_agirlik > 0),
    birim_hacim_m3 NUMERIC(10,4) NOT NULL CHECK (birim_hacim_m3 > 0),
    birim_fiyat    NUMERIC(10,2) NOT NULL CHECK (birim_fiyat >= 0)
);

CREATE TABLE stok (
    stok_id        INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    urun_id        INT NOT NULL REFERENCES urun(urun_id),
    raf_id         INT NOT NULL REFERENCES raf(raf_id),
    miktar         INT NOT NULL CHECK (miktar >= 0),
    son_guncelleme TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (urun_id, raf_id)
);

CREATE TABLE arac (
    arac_id     INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    plaka       VARCHAR(15) NOT NULL UNIQUE,
    arac_tipi   VARCHAR(50) NOT NULL,
    kapasite_kg NUMERIC(10,2) CHECK (kapasite_kg > 0),
    durum       VARCHAR(20) NOT NULL DEFAULT 'Müsait'
                CHECK (durum IN ('Müsait', 'Yolda', 'Bakımda'))
);

CREATE TABLE sevkiyat (
    sevkiyat_id     INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    musteri_id      INT NOT NULL REFERENCES musteri(kullanici_id),
    cikis_depo_id   INT NOT NULL REFERENCES depo(depo_id),
    arac_id         INT NOT NULL REFERENCES arac(arac_id),
    sevkiyat_tarihi TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    durum           VARCHAR(30) NOT NULL DEFAULT 'Hazırlanıyor'
                    CHECK (durum IN ('Hazırlanıyor', 'Yolda', 'Teslim Edildi', 'İptal')),
    toplam_tutar    NUMERIC(12,2) DEFAULT 0 CHECK (toplam_tutar >= 0)
);

CREATE TABLE sevkiyat_detay (
    detay_id    INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    sevkiyat_id INT NOT NULL REFERENCES sevkiyat(sevkiyat_id) ON DELETE CASCADE,
    urun_id     INT NOT NULL REFERENCES urun(urun_id),
    raf_id      INT NOT NULL REFERENCES raf(raf_id),
    adet        INT NOT NULL CHECK (adet > 0),
    birim_fiyat NUMERIC(10,2) NOT NULL CHECK (birim_fiyat >= 0)
);

CREATE TABLE stok_hareket_log (
    log_id       INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    urun_id      INT NOT NULL REFERENCES urun(urun_id),
    raf_id       INT NOT NULL REFERENCES raf(raf_id),
    islem_tipi   VARCHAR(20) NOT NULL CHECK (islem_tipi IN ('GIRIS', 'CIKIS')),
    miktar       INT NOT NULL CHECK (miktar > 0),
    islem_tarihi TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    aciklama     TEXT
);