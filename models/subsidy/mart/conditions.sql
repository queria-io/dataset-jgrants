{# 募集回 1 回 1 行の、対象になる条件。補助金を法人の所在地・業種・従業員数で絞るときに、配列と数値の比較で絞れるようにする。
   地方は都道府県に展開し、全国は 47 都道府県すべてを並べる。業種は日本標準産業分類の大分類コードにする。
   受付期間・補助金名などは rounds と subsidies にあり、ここには写さない。
   対応表に無い地域名・業種名が原典に現れたら、配列から黙って落とさずにビルドを止める。 #}

with region_prefectures(area_name, prefecture_codes) as (
    values
        ('北海道地方', ['01']),
        ('東北地方', ['02', '03', '04', '05', '06', '07']),
        ('関東・甲信越地方', ['08', '09', '10', '11', '12', '13', '14', '15', '19', '20']),
        ('東海・北陸地方', ['16', '17', '18', '21', '22', '23', '24']),
        ('近畿地方', ['25', '26', '27', '28', '29', '30']),
        ('中国地方', ['31', '32', '33', '34', '35']),
        ('四国地方', ['36', '37', '38', '39']),
        ('九州・沖縄地方', ['40', '41', '42', '43', '44', '45', '46', '47'])
),

industry_codes(industry, industry_code) as (
    values
        ('農業、林業', 'A'),
        ('漁業', 'B'),
        ('鉱業、採石業、砂利採取業', 'C'),
        ('建設業', 'D'),
        ('製造業', 'E'),
        ('電気・ガス・熱供給・水道業', 'F'),
        ('情報通信業', 'G'),
        ('運輸業、郵便業', 'H'),
        ('卸売業、小売業', 'I'),
        ('金融業、保険業', 'J'),
        ('不動産業、物品賃貸業', 'K'),
        ('学術研究、専門・技術サービス業', 'L'),
        ('宿泊業、飲食サービス業', 'M'),
        ('生活関連サービス業、娯楽業', 'N'),
        ('教育、学習支援業', 'O'),
        ('医療、福祉', 'P'),
        ('複合サービス事業', 'Q'),
        ('サービス業（他に分類されないもの）', 'R'),
        ('公務（他に分類されるものを除く）', 'S'),
        ('分類不能の産業', 'T')
),

area_prefectures as (
    -- 区分の判定できない地域 (area_level が NULL) も地方の対応表で引き、無ければ止める
    select a.round_id, unnest(coalesce(r.prefecture_codes, error('unknown area: ' || a.area_name))) as prefecture_code
    from {{ ref('round_areas') }} as a
    left join region_prefectures as r using (area_name)
    where a.area_level = 'region' or a.area_level is null
    union
    select round_id, prefecture_code
    from {{ ref('round_areas') }}
    where area_level = 'prefecture'
    union
    select a.round_id, p.prefecture_code
    from {{ ref('round_areas') }} as a
    cross join (select distinct unnest(prefecture_codes) as prefecture_code from region_prefectures) as p
    where a.area_level = 'national'
),

prefectures as (
    select round_id, list(prefecture_code order by prefecture_code) as prefecture_codes
    from area_prefectures
    group by round_id
),

national as (
    select distinct round_id
    from {{ ref('round_areas') }}
    where area_level = 'national'
),

industries as (
    select
        s.subsidy_id,
        list(coalesce(c.industry_code, error('unknown industry: ' || s.industry)) order by c.industry_code) as industry_codes
    from (select subsidy_id, unnest(industries) as industry from {{ ref('subsidies') }}) as s
    left join industry_codes as c using (industry)
    group by s.subsidy_id
)

select
    r.round_id,
    r.subsidy_id,
    n.round_id is not null as is_national,
    coalesce(p.prefecture_codes, []) as prefecture_codes,
    -- 法人の市区町村名と前方一致で比較できるように、空白 (原典には「三重県　鈴鹿市」がある) と先頭の都道府県名を除く
    nullif(regexp_replace(
        regexp_replace(s.title_municipality, '[\s　]', '', 'g'),
        '^(北海道|東京都|大阪府|京都府|[^都道府県]{2,3}県)', ''
    ), '') as municipality_name,
    i.industry_codes,
    -- 原典は「300名以下」「901名以上」「従業員数の制約なし」の形。制約なしと未記入は両方 NULL
    try_cast(regexp_extract(s.target_number_of_employees, '^(\d+)名以下$', 1) as integer) as employees_max,
    try_cast(regexp_extract(s.target_number_of_employees, '^(\d+)名以上$', 1) as integer) as employees_min
from {{ ref('rounds') }} as r
join {{ ref('subsidies') }} as s using (subsidy_id)
left join national as n using (round_id)
left join prefectures as p using (round_id)
left join industries as i using (subsidy_id)
