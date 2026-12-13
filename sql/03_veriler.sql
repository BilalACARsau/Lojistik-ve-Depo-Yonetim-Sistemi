-- 03: Ornek veriler (01 ve 02'den sonra calistirilir)
-- DIKKAT: Tablolardaki mevcut verileri siler ve ID'leri 1'den baslatir.
BEGIN;

TRUNCATE ulke, sehir, depo, depo_bolgesi, raf, kullanici, personel, musteri, kategori,
    urun, stok, arac, sevkiyat, sevkiyat_detay, stok_hareket_log RESTART IDENTITY CASCADE;

INSERT INTO ulke (ulke_adi) VALUES ('Türkiye'), ('Almanya'), ('Bulgaristan');

INSERT INTO sehir (ulke_id, sehir_adi) VALUES
(1, 'Sakarya'), (1, 'İstanbul'), (1, 'Ankara'), (2, 'Hamburg'), (3, 'Sofya');

INSERT INTO depo (sehir_id, depo_adi, kapasite_m3) VALUES
(1, 'Sakarya Ana Depo', 500), (2, 'Tuzla Aktarma Deposu', 800), (3, 'Ankara Bölge Deposu', 350);

INSERT INTO depo_bolgesi (depo_id, bolge_kodu, sicaklik_tipi) VALUES
(1, 'A', 'Kuru Yük'), (1, 'B', 'Soğuk Hava'), (2, 'A', 'Kuru Yük'), (3, 'A', 'Kuru Yük');

INSERT INTO raf (bolge_id, raf_kodu, maks_agirlik) VALUES
(1, 'A-01', 2000), (2, 'B-01', 1500), (3, 'A-01', 3000), (4, 'A-01', 2000), (1, 'A-02', 2000);

-- 1-3 personel, 4-6 musteri
INSERT INTO kullanici (ad, soyad, eposta, telefon) VALUES
('Ahmet', 'Yılmaz', 'ahmet.yilmaz@example.com', '05000000001'),
('Ayşe',  'Demir',  'ayse.demir@example.com',   '05000000002'),
('Mehmet','Kaya',   'mehmet.kaya@example.com',  '05000000003'),
('Zeynep','Çelik',  'zeynep.celik@example.com', '05000000004'),
('Can',   'Şahin',  'can.sahin@example.com',    '05000000005'),
('Elif',  'Aydın',  'elif.aydin@example.com',   '05000000006');

INSERT INTO personel (kullanici_id, depo_id, gorev, maas) VALUES
(1, 1, 'Depo Müdürü', 65000), (2, 2, 'Forklift Operatörü', 38000), (3, 3, 'Stok Sorumlusu', 42000);

INSERT INTO musteri (kullanici_id, firma_adi, vergi_no, adres) VALUES
(4, 'Çelik Gıda Ltd.',  '1111111111', 'Serdivan / Sakarya'),
(5, 'Şahin Elektronik', '2222222222', 'Kadıköy / İstanbul'),
(6, 'Aydın Market A.Ş.','3333333333', 'Çankaya / Ankara');

INSERT INTO kategori (kategori_adi) VALUES ('Gıda'), ('Elektronik'), ('Temizlik');

INSERT INTO urun (kategori_id, urun_kodu, urun_adi, birim_agirlik, birim_hacim_m3, birim_fiyat) VALUES
(1, 'GD-001', 'Makarna Kolisi',       10, 0.0400, 250),
(1, 'GD-002', 'Dondurulmuş Sebze',    12, 0.0500, 420),
(2, 'EL-001', 'LED Monitör',           5, 0.0800, 3500),
(2, 'EL-002', 'Kablosuz Klavye Kolisi',8, 0.0600, 4800),
(3, 'TM-001', 'Deterjan Kolisi',      15, 0.0450, 600);

-- Loglari trg_stok_log_kaydet otomatik yazar
INSERT INTO stok (urun_id, raf_id, miktar) VALUES
(1, 1, 150), (2, 2, 100), (3, 3, 80), (4, 3, 60), (5, 4, 120), (5, 5, 90), (1, 4, 70);

INSERT INTO arac (plaka, arac_tipi, kapasite_kg) VALUES
('54 ABC 101', 'Kamyon', 8000), ('34 DEF 202', 'Tır', 24000),
('06 GHI 303', 'Kamyonet', 1500), ('54 JKL 404', 'Frigorifik Kamyon', 10000);

INSERT INTO sevkiyat (musteri_id, cikis_depo_id, arac_id) VALUES
(4, 1, 4), (5, 2, 2), (6, 3, 3);

-- Stok dusme ve toplam tutar tetikleyicilerle yapilir
INSERT INTO sevkiyat_detay (sevkiyat_id, urun_id, raf_id, adet, birim_fiyat) VALUES
(1, 1, 1, 20, 250),
(1, 2, 2, 10, 420),
(2, 3, 3, 15, 3500),
(2, 4, 3,  5, 4800),
(3, 5, 4, 30, 600);

UPDATE sevkiyat SET durum = 'Teslim Edildi' WHERE sevkiyat_id = 3;
UPDATE sevkiyat SET durum = 'Yolda' WHERE sevkiyat_id = 2;

COMMIT;