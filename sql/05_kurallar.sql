-- 05: Ek is kurallari (01-04'ten sonra calistirilir, tekrar calistirilabilir)

-- 1) Kalitim: ayrik (personel VE musteri olunamaz)
CREATE OR REPLACE FUNCTION tf_kalitim_ayrik() RETURNS TRIGGER AS $$
BEGIN
    PERFORM 1 FROM kullanici WHERE kullanici_id = NEW.kullanici_id FOR UPDATE;
    IF (TG_TABLE_NAME = 'personel' AND EXISTS (SELECT 1 FROM musteri WHERE kullanici_id = NEW.kullanici_id))
    OR (TG_TABLE_NAME = 'musteri' AND EXISTS (SELECT 1 FROM personel WHERE kullanici_id = NEW.kullanici_id)) THEN
        RAISE EXCEPTION 'Kullanici % hem personel hem musteri olamaz.', NEW.kullanici_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE TRIGGER trg_personel_ayrik BEFORE INSERT OR UPDATE ON personel
FOR EACH ROW EXECUTE FUNCTION tf_kalitim_ayrik();
CREATE OR REPLACE TRIGGER trg_musteri_ayrik BEFORE INSERT OR UPDATE ON musteri
FOR EACH ROW EXECUTE FUNCTION tf_kalitim_ayrik();

-- 1b) Kalitim: tam (her kullanici islem sonunda bir alt tipte olmali)
CREATE OR REPLACE FUNCTION tf_kalitim_tam() RETURNS TRIGGER AS $$
DECLARE
    v_id INT;
BEGIN
    IF TG_TABLE_NAME = 'kullanici' THEN v_id := NEW.kullanici_id;
    ELSE v_id := OLD.kullanici_id;
    END IF;
    IF EXISTS (SELECT 1 FROM kullanici WHERE kullanici_id = v_id)
       AND NOT EXISTS (SELECT 1 FROM personel WHERE kullanici_id = v_id)
       AND NOT EXISTS (SELECT 1 FROM musteri WHERE kullanici_id = v_id) THEN
        RAISE EXCEPTION 'Kullanici % personel veya musteri olmali.', v_id;
    END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_kullanici_tam ON kullanici;
CREATE CONSTRAINT TRIGGER trg_kullanici_tam AFTER INSERT ON kullanici
DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION tf_kalitim_tam();
DROP TRIGGER IF EXISTS trg_personel_tam ON personel;
CREATE CONSTRAINT TRIGGER trg_personel_tam AFTER DELETE OR UPDATE ON personel
DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION tf_kalitim_tam();
DROP TRIGGER IF EXISTS trg_musteri_tam ON musteri;
CREATE CONSTRAINT TRIGGER trg_musteri_tam AFTER DELETE OR UPDATE ON musteri
DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION tf_kalitim_tam();

-- 2a) Raf agirlik ve depo hacim kapasitesi (yalnizca stok artarken)
CREATE OR REPLACE FUNCTION tf_stok_kapasite_kontrol() RETURNS TRIGGER AS $$
DECLARE
    v_depo INT;
    v_maks NUMERIC;
    v_kap  NUMERIC;
BEGIN
    IF TG_OP = 'UPDATE' THEN
        IF NEW.raf_id = OLD.raf_id AND NEW.urun_id = OLD.urun_id AND NEW.miktar <= OLD.miktar THEN
            RETURN NULL;
        END IF;
    END IF;

    SELECT d.depo_id, d.kapasite_m3, r.maks_agirlik INTO v_depo, v_kap, v_maks
    FROM raf r
    JOIN depo_bolgesi b ON b.bolge_id = r.bolge_id
    JOIN depo d ON d.depo_id = b.depo_id
    WHERE r.raf_id = NEW.raf_id
    FOR UPDATE OF d;

    IF (SELECT SUM(s.miktar * u.birim_agirlik) FROM stok s
        JOIN urun u ON u.urun_id = s.urun_id WHERE s.raf_id = NEW.raf_id) > v_maks THEN
        RAISE EXCEPTION 'Raf agirlik kapasitesi asiliyor (en fazla % kg).', v_maks;
    END IF;

    IF (SELECT SUM(s.miktar * u.birim_hacim_m3) FROM stok s
        JOIN urun u ON u.urun_id = s.urun_id
        JOIN raf r ON r.raf_id = s.raf_id
        JOIN depo_bolgesi b ON b.bolge_id = r.bolge_id
        WHERE b.depo_id = v_depo) > v_kap THEN
        RAISE EXCEPTION 'Depo hacim kapasitesi asiliyor (en fazla % m3).', v_kap;
    END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE TRIGGER trg_stok_kapasite_kontrol AFTER INSERT OR UPDATE ON stok
FOR EACH ROW EXECUTE FUNCTION tf_stok_kapasite_kontrol();

-- 2b) Arac yuk kapasitesi; 3a) detay yalnizca 'Hazırlanıyor' iken eklenir/silinir
CREATE OR REPLACE FUNCTION tf_detay_kontrol() RETURNS TRIGGER AS $$
DECLARE
    v_durum VARCHAR;
    v_kap   NUMERIC;
    v_yuk   NUMERIC;
BEGIN
    IF TG_OP = 'DELETE' THEN
        -- Sevkiyat silinirken (cascade) ust kayit gorunmez, v_durum NULL kalir
        SELECT durum INTO v_durum FROM sevkiyat WHERE sevkiyat_id = OLD.sevkiyat_id;
        IF v_durum <> 'Hazırlanıyor' THEN
            RAISE EXCEPTION 'Bu durumdaki sevkiyatin detayi silinemez: %', v_durum;
        END IF;
        RETURN OLD;
    END IF;

    SELECT s.durum, a.kapasite_kg INTO v_durum, v_kap
    FROM sevkiyat s JOIN arac a ON a.arac_id = s.arac_id
    WHERE s.sevkiyat_id = NEW.sevkiyat_id
    FOR UPDATE OF s;

    IF v_durum <> 'Hazırlanıyor' THEN
        RAISE EXCEPTION 'Bu durumdaki sevkiyata urun eklenemez: %', v_durum;
    END IF;

    SELECT COALESCE(SUM(d.adet * u.birim_agirlik), 0) INTO v_yuk
    FROM sevkiyat_detay d JOIN urun u ON u.urun_id = d.urun_id
    WHERE d.sevkiyat_id = NEW.sevkiyat_id;
    v_yuk := v_yuk + NEW.adet * COALESCE((SELECT birim_agirlik FROM urun WHERE urun_id = NEW.urun_id), 0);

    IF v_yuk > v_kap THEN
        RAISE EXCEPTION 'Arac kapasitesi asiliyor (yuk % kg, kapasite % kg).', v_yuk, v_kap;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE TRIGGER trg_detay_kontrol BEFORE INSERT OR DELETE ON sevkiyat_detay
FOR EACH ROW EXECUTE FUNCTION tf_detay_kontrol();

-- 3b) Iptalde stok geri eklenir; durum ve silme kurallari
CREATE OR REPLACE FUNCTION tf_sevkiyat_iptal() RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        IF OLD.durum <> 'Hazırlanıyor' THEN
            RAISE EXCEPTION 'Yalnizca hazirlanan sevkiyat silinebilir.';
        END IF;
        RETURN OLD;
    END IF;

    IF OLD.durum = 'İptal' AND (NEW.durum <> 'İptal' OR NEW.arac_id <> OLD.arac_id) THEN
        RAISE EXCEPTION 'Iptal edilen sevkiyat degistirilemez.';
    END IF;

    IF NEW.durum = 'İptal' AND OLD.durum <> 'İptal' THEN
        IF OLD.durum = 'Teslim Edildi' THEN
            RAISE EXCEPTION 'Teslim edilen sevkiyat iptal edilemez.';
        END IF;
        UPDATE stok s SET miktar = s.miktar + t.adet, son_guncelleme = CURRENT_TIMESTAMP
        FROM (SELECT urun_id, raf_id, SUM(adet) AS adet FROM sevkiyat_detay
              WHERE sevkiyat_id = OLD.sevkiyat_id GROUP BY urun_id, raf_id) t
        WHERE s.urun_id = t.urun_id AND s.raf_id = t.raf_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE TRIGGER trg_sevkiyat_iptal BEFORE UPDATE OF durum, arac_id OR DELETE ON sevkiyat
FOR EACH ROW EXECUTE FUNCTION tf_sevkiyat_iptal();
