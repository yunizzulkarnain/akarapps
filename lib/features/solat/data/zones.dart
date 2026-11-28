// JAKIM solat zones (60). Source: https://api.waktusolat.app/zones (Nov 2026).
// Generated once; edit by hand if JAKIM changes zones.

class Zone {
  final String code; // e.g. "SGR01"
  final String state; // negeri
  final String areas; // daerah covered
  const Zone(this.code, this.state, this.areas);
}

const zones = <Zone>[
  Zone('JHR01', 'Johor', 'Pulau Aur dan Pulau Pemanggil'),
  Zone('JHR02', 'Johor', 'Johor Bahru, Kota Tinggi, Mersing, Kulai'),
  Zone('JHR03', 'Johor', 'Kluang, Pontian'),
  Zone('JHR04', 'Johor', 'Batu Pahat, Muar, Segamat, Gemas Johor, Tangkak'),
  Zone('KDH01', 'Kedah', 'Kota Setar, Kubang Pasu, Pokok Sena (Daerah Kecil)'),
  Zone('KDH02', 'Kedah', 'Kuala Muda, Yan, Pendang'),
  Zone('KDH03', 'Kedah', 'Padang Terap, Sik'),
  Zone('KDH04', 'Kedah', 'Baling'),
  Zone('KDH05', 'Kedah', 'Bandar Baharu, Kulim'),
  Zone('KDH06', 'Kedah', 'Langkawi'),
  Zone('KDH07', 'Kedah', 'Puncak Gunung Jerai'),
  Zone(
    'KTN01',
    'Kelantan',
    'Bachok, Kota Bharu, Machang, Pasir Mas, Pasir Puteh, Tanah Merah, Tumpat, Kuala Krai, Mukim Chiku',
  ),
  Zone(
    'KTN02',
    'Kelantan',
    'Gua Musang (Daerah Galas Dan Bertam), Jeli, Jajahan Kecil Lojing',
  ),
  Zone('MLK01', 'Melaka', 'SELURUH NEGERI MELAKA'),
  Zone('NGS01', 'Negeri Sembilan', 'Tampin, Jempol'),
  Zone('NGS02', 'Negeri Sembilan', 'Jelebu, Kuala Pilah, Rembau'),
  Zone('NGS03', 'Negeri Sembilan', 'Port Dickson, Seremban'),
  Zone('PHG01', 'Pahang', 'Pulau Tioman'),
  Zone('PHG02', 'Pahang', 'Kuantan, Pekan, Muadzam Shah'),
  Zone('PHG03', 'Pahang', 'Jerantut, Temerloh, Maran, Bera, Chenor, Jengka'),
  Zone('PHG04', 'Pahang', 'Bentong, Lipis, Raub'),
  Zone('PHG05', 'Pahang', 'Genting Sempah, Janda Baik, Bukit Tinggi'),
  Zone('PHG06', 'Pahang', 'Cameron Highlands, Genting Higlands, Bukit Fraser'),
  Zone(
    'PHG07',
    'Pahang',
    'Zon Khas Daerah Rompin, (Mukim Rompin, Mukim Endau, Mukim Pontian)',
  ),
  Zone('PRK01', 'Perak', 'Tapah, Slim River, Tanjung Malim'),
  Zone('PRK02', 'Perak', 'Kuala Kangsar, Sg. Siput , Ipoh, Batu Gajah, Kampar'),
  Zone('PRK03', 'Perak', 'Lenggong, Pengkalan Hulu, Grik'),
  Zone('PRK04', 'Perak', 'Temengor, Belum'),
  Zone(
    'PRK05',
    'Perak',
    'Kg Gajah, Teluk Intan, Bagan Datuk, Seri Iskandar, Beruas, Parit, Lumut, Sitiawan, Pulau Pangkor',
  ),
  Zone('PRK06', 'Perak', 'Selama, Taiping, Bagan Serai, Parit Buntar'),
  Zone('PRK07', 'Perak', 'Bukit Larut'),
  Zone('PLS01', 'Perlis', 'SELURUH NEGERI PERLIS'),
  Zone('PNG01', 'Pulau Pinang', 'SELURUH NEGERI PULAU PINANG'),
  Zone(
    'SBH01',
    'Sabah',
    'Bahagian Sandakan (Timur), Bukit Garam, Semawang, Temanggong, Tambisan, Bandar Sandakan, Sukau',
  ),
  Zone(
    'SBH02',
    'Sabah',
    'Beluran, Telupid, Pinangah, Terusan, Kuamut, Bahagian Sandakan (Barat)',
  ),
  Zone(
    'SBH03',
    'Sabah',
    'Lahad Datu, Silabukan, Kunak, Sahabat, Semporna, Tungku, Bahagian Tawau (Timur)',
  ),
  Zone(
    'SBH04',
    'Sabah',
    'Bandar Tawau, Balong, Merotai, Kalabakan, Bahagian Tawau (Barat)',
  ),
  Zone(
    'SBH05',
    'Sabah',
    'Kudat, Kota Marudu, Pitas, Pulau Banggi, Bahagian Kudat',
  ),
  Zone('SBH06', 'Sabah', 'Gunung Kinabalu'),
  Zone(
    'SBH07',
    'Sabah',
    'Kota Kinabalu, Ranau, Kota Belud, Tuaran, Penampang, Papar, Putatan, Bahagian Pantai Barat',
  ),
  Zone(
    'SBH08',
    'Sabah',
    'Pensiangan, Keningau, Tambunan, Nabawan, Bahagian Pendalaman (Atas)',
  ),
  Zone(
    'SBH09',
    'Sabah',
    'Beaufort, Kuala Penyu, Sipitang, Tenom, Long Pasia, Membakut, Weston, Bahagian Pendalaman (Bawah)',
  ),
  Zone('SWK01', 'Sarawak', 'Limbang, Lawas, Sundar, Trusan'),
  Zone('SWK02', 'Sarawak', 'Miri, Niah, Bekenu, Sibuti, Marudi'),
  Zone('SWK03', 'Sarawak', 'Pandan, Belaga, Suai, Tatau, Sebauh, Bintulu'),
  Zone(
    'SWK04',
    'Sarawak',
    'Sibu, Mukah, Dalat, Song, Igan, Oya, Balingian, Kanowit, Kapit',
  ),
  Zone(
    'SWK05',
    'Sarawak',
    'Sarikei, Matu, Julau, Rajang, Daro, Bintangor, Belawai',
  ),
  Zone(
    'SWK06',
    'Sarawak',
    'Lubok Antu, Sri Aman, Roban, Debak, Kabong, Lingga, Engkelili, Betong, Spaoh, Pusa, Saratok',
  ),
  Zone('SWK07', 'Sarawak', 'Serian, Simunjan, Samarahan, Sebuyau, Meludam'),
  Zone('SWK08', 'Sarawak', 'Kuching, Bau, Lundu, Sematan'),
  Zone('SWK09', 'Sarawak', 'Zon Khas (Kampung Patarikan)'),
  Zone(
    'SGR01',
    'Selangor',
    'Gombak, Petaling, Sepang, Hulu Langat, Hulu Selangor, Shah Alam',
  ),
  Zone('SGR02', 'Selangor', 'Kuala Selangor, Sabak Bernam'),
  Zone('SGR03', 'Selangor', 'Klang, Kuala Langat'),
  Zone('TRG01', 'Terengganu', 'Kuala Terengganu, Marang, Kuala Nerus'),
  Zone('TRG02', 'Terengganu', 'Besut, Setiu'),
  Zone('TRG03', 'Terengganu', 'Hulu Terengganu'),
  Zone('TRG04', 'Terengganu', 'Dungun, Kemaman'),
  Zone('WLY01', 'Wilayah Persekutuan', 'Kuala Lumpur, Putrajaya'),
  Zone('WLY02', 'Wilayah Persekutuan', 'Labuan'),
];

Zone? zoneByCode(String code) {
  for (final z in zones) {
    if (z.code == code) return z;
  }
  return null;
}
