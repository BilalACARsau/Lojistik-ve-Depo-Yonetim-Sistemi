-- 02: Tetikleyiciler

-- Stok eklenince / degisince hareket kaydi yazar
CREATE OR REPLACE FUNCTION tf_stok_log_kaydet() RETURNS TRIGGER AS $$
DECLARE
    eski INT := 0;
    fark INT;
BEGIN
    IF TG_OP = 'UPDATE' THEN
        eski := OLD.miktar;
    END IF;
    fark := NEW.miktar - eski;
    IF fark <> 0 THEN
        INSERT INTO stok_hareket_log (urun_id, raf_id, islem_tipi, miktar, aciklama)
        VALUES (NEW.urun_id, NEW.raf_id,
                CASE WHEN fark > 0 THEN 'GIRIS' ELSE 'CIKIS' END,
                ABS(fark),
                format('Eski: %s, Yeni: %s', eski, NEW.miktar));
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE TRIGGER trg_stok_log_kaydet
AFTER INSERT OR UPDATE ON stok
FOR EACH ROW EXECUTE FUNCTION tf_stok_log_kaydet();

--Sevkiyat detayi eklenince stogu duser, silinince geri ekler
CREATE OR REPLACE FUNCTION tf_stok_dus_sevkiyat() RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'UPDATE' THEN
        RAISE EXCEPTION 'Sevkiyat detayi guncellenemez; silip yeniden ekleyin.';
    END IF;

    IF TG_OP = 'DELETE' THEN
        UPDATE stok SET miktar = miktar + OLD.adet, son_guncelleme = CURRENT_TIMESTAMP
        WHERE urun_id = OLD.urun_id AND raf_id = OLD.raf_id;
        RETURN OLD;
    END IF;

    -- Raf, sevkiyatin cikis deposunda mi?
    IF NOT EXISTS (
        SELECT 1 FROM sevkiyat s
        JOIN depo_bolgesi b ON b.depo_id = s.cikis_depo_id
        JOIN raf r ON r.bolge_id = b.bolge_id
        WHERE s.sevkiyat_id = NEW.sevkiyat_id AND r.raf_id = NEW.raf_id
    ) THEN
        RAISE EXCEPTION 'Raf % cikis deposuna ait degil.', NEW.raf_id;
    END IF;

    UPDATE stok SET miktar = miktar - NEW.adet, son_guncelleme = CURRENT_TIMESTAMP
    WHERE urun_id = NEW.urun_id AND raf_id = NEW.raf_id AND miktar >= NEW.adet;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Yetersiz stok (urun %, raf %, istenen %).',
            NEW.urun_id, NEW.raf_id, NEW.adet;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE TRIGGER trg_stok_dus_sevkiyat
BEFORE INSERT OR UPDATE OR DELETE ON sevkiyat_detay
FOR EACH ROW EXECUTE FUNCTION tf_stok_dus_sevkiyat();

-- Sevkiyatin toplam tutarini gunceller
CREATE OR REPLACE FUNCTION tf_sevkiyat_tutar_hesapla() RETURNS TRIGGER AS $$
DECLARE
    v_id INT;
BEGIN
    IF TG_OP = 'DELETE' THEN
        v_id := OLD.sevkiyat_id;
    ELSE
        v_id := NEW.sevkiyat_id;
    END IF;

    UPDATE sevkiyat SET toplam_tutar =
        (SELECT COALESCE(SUM(adet * birim_fiyat), 0)
         FROM sevkiyat_detay WHERE sevkiyat_id = v_id)
    WHERE sevkiyat_id = v_id;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE TRIGGER trg_sevkiyat_tutar_hesapla
AFTER INSERT OR DELETE ON sevkiyat_detay
FOR EACH ROW EXECUTE FUNCTION tf_sevkiyat_tutar_hesapla();

-- Arac durumunu sevkiyata gore degistirir
CREATE OR REPLACE FUNCTION tf_arac_durum_guncelle() RETURNS TRIGGER AS $$
BEGIN
    -- Eski aktif sevkiyat bitti / iptal edildi / silindi: araci bosalt
    IF TG_OP <> 'INSERT' THEN
        IF OLD.durum IN ('Hazırlanıyor', 'Yolda') THEN
            UPDATE arac SET durum = 'Müsait' WHERE arac_id = OLD.arac_id;
        END IF;
    END IF;

    -- Yeni aktif sevkiyat: arac musait olmali
    IF TG_OP <> 'DELETE' THEN
        IF NEW.durum IN ('Hazırlanıyor', 'Yolda') THEN
            UPDATE arac SET durum = 'Yolda'
            WHERE arac_id = NEW.arac_id AND durum = 'Müsait';
            IF NOT FOUND THEN
                RAISE EXCEPTION 'Arac % musait degil.', NEW.arac_id;
            END IF;
        END IF;
    END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE TRIGGER trg_arac_durum_guncelle
AFTER INSERT OR DELETE OR UPDATE OF durum, arac_id ON sevkiyat
FOR EACH ROW EXECUTE FUNCTION tf_arac_durum_guncelle();