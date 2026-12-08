# frozen_string_literal: true
# 우아유치원: 설립 유형·반 구성·운영시간 × 지역 목록 페이지
require_relative 'cat_pages'

module WooaCatSite
  # key => [slug, 표시명, 판별 람다]
  KINDS = {
    'public' => ['public', '공립유치원', ->(k) { k['foundType'].to_s.start_with?('공립') }],
    'attached' => ['attached', '병설유치원', ->(k) { k['foundType'].to_s.include?('병설') }],
    'single' => ['standalone', '단설유치원', ->(k) { k['foundType'].to_s.include?('단설') }],
    'private' => ['private', '사립유치원', ->(k) { k['foundType'].to_s.start_with?('사립') }],
    'age3' => ['age3', '만 3세반 있는 유치원', ->(k) { k.dig('classes', 'age3').to_i.positive? }],
    'mixed' => ['mixed-age', '혼합연령반 있는 유치원', ->(k) { k.dig('classes', 'mixed').to_i.positive? }],
    'special' => ['special-class', '특수학급 있는 유치원', ->(k) { k.dig('classes', 'special').to_i.positive? }],
    'late' => ['late', '저녁 7시 이후까지 운영하는 유치원', ->(k) { k['operHours'].to_s =~ /~\s*(19|2\d):/ }],
    'large' => ['large', '원아 100명 이상 유치원', ->(k) { k['totalStudents'].to_i >= 100 }]
  }.freeze

  class Generator < Jekyll::Generator
    safe true
    priority :low

    def generate(site)
      path = File.join(site.source, '_rawdata/kinder.json')
      return unless File.exist?(path)

      hub = File.join(site.source, '_rawdata/hub_items.json')
      places = File.exist?(hub) ? JSON.parse(File.read(hub, encoding: 'utf-8')).to_h { |i| [i['slug'], i] } : {}
      rows = JSON.parse(File.read(path, encoding: 'utf-8')).reject { |k| k['slug'].to_s.empty? }
      items = rows.map do |k|
        place = places[k['slug']] || {}
        extra = []
        extra << "원아 #{k['totalStudents']}명 (정원 #{k['capacity']}명)" if k['totalStudents'].to_i.positive?
        extra << "#{k['totalClasses']}학급" if k['totalClasses'].to_i.positive?
        extra << "운영 #{k['operHours']}" unless k['operHours'].to_s.empty?
        { name: k['kinderName'], url: "/kinder/#{k['slug']}/", cats: KINDS.filter_map { |key, (_, _, test)| key if test.call(k) },
          sido: place['doShort'] || k['sido_nm'].to_s, city: place['sigungu'] || k['sggu_nm'].to_s,
          dong: place['dong'].to_s, addr: k['addr'], phone: k['tel'].to_s, sub: k['foundType'].to_s,
          extra: extra.join(' · '), students: k['totalStudents'].to_i, capacity: k['capacity'].to_i,
          classes: k['totalClasses'].to_i }
      end

      builder = WooaCat::Builder.new(site, items, conf)
      n = builder.build
      site.pages.each do |page|
        layout = page.data['layout']
        sido = page.data['doShort'] || page.data['sido'] || page.data['do_name']
        next unless sido && %w[region hub_sg hub_dong].include?(layout)

        city = layout == 'region' ? nil : page.data['sigungu']
        dong = layout == 'hub_dong' ? page.data['dong'] : nil
        page.data['catLinks'] = builder.links_for(sido, city, dong)
      end
      Jekyll.logger.info 'CatGenerator:', "유치원 조건×지역 페이지 #{n}개"
    end

    private

    def conf
      {
        slugs: KINDS.to_h { |c, v| [c, v[0]] },
        labels: KINDS.to_h { |c, v| [c, v[1]] },
        title_tail: '원아수·운영시간',
        index_title: '조건별 유치원 찾기',
        index_lead: '병설·단설·사립 같은 설립 유형이나 만 3세반, 특수학급, 늦은 운영시간 조건으로 우리 동네 유치원을 찾을 수 있습니다.',
        source: '유치원알리미 공시 자료 기준입니다. 반 편성과 운영시간은 해마다 바뀌므로 지원 전에 유치원에 확인하세요.',
        stats: method(:stats),
        faq: [
          ['유치원 입학은 어떻게 신청하나요?', '대부분 유치원 입학관리시스템(처음학교로)에서 매년 가을에 접수합니다. 일정과 우선모집 조건은 시도교육청 안내를 확인하세요.'],
          ['병설과 단설은 무엇이 다른가요?', '병설은 초등학교에 딸린 유치원이고, 단설은 유치원만 따로 운영하는 공립 유치원입니다.']
        ]
      }
    end

    def stats(list, _kind)
      lines = []
      students = list.sum { |i| i[:students] }
      capacity = list.sum { |i| i[:capacity] }
      lines << "원아 수 합계: #{WooaHub.comma(students)}명 / 정원 #{WooaHub.comma(capacity)}명" if students.positive? && capacity.positive?
      big = list.max_by { |i| i[:students] }
      lines << "원아가 가장 많은 곳: #{big[:name]} (#{WooaHub.comma(big[:students])}명)" if big && big[:students].positive?
      types = WooaHub.tally(list.map { |i| i[:sub] })
      lines << "설립 유형: #{types.map { |t, n| "#{t} #{WooaHub.comma(n)}곳" }.join(', ')}" unless types.empty?
      return '' if lines.empty?

      %(<ul class="hub-facts">#{lines.map { |l| "<li>#{WooaHub.h(l)}</li>" }.join}</ul>)
    end
  end
end
