#!/usr/bin/env ruby
# frozen_string_literal: true

# Renders the static landing page for every locale in docs/.
# Source copy lives in site/template.html.erb + site/locales/*.yml.

require 'erb'
require 'fileutils'
require 'yaml'

ROOT = File.expand_path('..', __dir__)
SITE_URL = 'https://ftuyama.github.io/flaky-rspec-reporter/'
TEMPLATE_PATH = File.join(ROOT, 'site/template.html.erb')
LOCALES_PATH = File.join(ROOT, 'site/locales')
OUTPUT_DIR = File.join(ROOT, 'docs')

LOCALES = [
  { code: 'en',    html_lang: 'en',    og_locale: 'en_US', dir: '',        label: 'EN', name: 'English' },
  { code: 'pt-br', html_lang: 'pt-BR', og_locale: 'pt_BR', dir: 'pt-br/',  label: 'PT', name: 'Português' },
  { code: 'es',    html_lang: 'es',    og_locale: 'es_ES', dir: 'es/',     label: 'ES', name: 'Español' },
  { code: 'fr',    html_lang: 'fr',    og_locale: 'fr_FR', dir: 'fr/',     label: 'FR', name: 'Français' },
  { code: 'de',    html_lang: 'de',    og_locale: 'de_DE', dir: 'de/',     label: 'DE', name: 'Deutsch' },
  { code: 'it',    html_lang: 'it',    og_locale: 'it_IT', dir: 'it/',     label: 'IT', name: 'Italiano' },
  { code: 'nl',    html_lang: 'nl',    og_locale: 'nl_NL', dir: 'nl/',     label: 'NL', name: 'Nederlands' },
  { code: 'ru',    html_lang: 'ru',    og_locale: 'ru_RU', dir: 'ru/',     label: 'RU', name: 'Русский' },
  { code: 'tr',    html_lang: 'tr',    og_locale: 'tr_TR', dir: 'tr/',     label: 'TR', name: 'Türkçe' },
  { code: 'ar',    html_lang: 'ar',    og_locale: 'ar_AR', dir: 'ar/',     label: 'AR', name: 'العربية', rtl: true },
  { code: 'hi',    html_lang: 'hi',    og_locale: 'hi_IN', dir: 'hi/',     label: 'HI', name: 'हिन्दी' },
  { code: 'id',    html_lang: 'id',    og_locale: 'id_ID', dir: 'id/',     label: 'ID', name: 'Bahasa Indonesia' },
  { code: 'ja',    html_lang: 'ja',    og_locale: 'ja_JP', dir: 'ja/',     label: 'JA', name: '日本語' },
  { code: 'ko',    html_lang: 'ko',    og_locale: 'ko_KR', dir: 'ko/',     label: 'KO', name: '한국어' },
  { code: 'zh-cn', html_lang: 'zh-CN', og_locale: 'zh_CN', dir: 'zh-cn/',  label: 'ZH', name: '简体中文' }
].map { |locale| locale.merge(url: SITE_URL + locale[:dir]) }.freeze

class Page
  attr_reader :locale, :locales, :page_url

  def initialize(locale, locales, translations)
    @locale = locale
    @locales = locales
    @translations = translations
    @page_url = locale[:url]
  end

  def site_url
    SITE_URL
  end

  def t(key)
    @translations.fetch(key) { raise "missing #{locale[:code]} translation: #{key}" }
  end

  def render
    ERB.new(File.read(TEMPLATE_PATH), trim_mode: '-').result(binding)
  end
end

def load_translations
  LOCALES.to_h do |locale|
    path = File.join(LOCALES_PATH, "#{locale[:code]}.yml")
    [locale[:code], YAML.safe_load_file(path, aliases: true)]
  end
end

def validate_translations!(translations)
  reference = translations.fetch('en').keys
  translations.each do |code, values|
    missing = reference - values.keys
    extra = values.keys - reference
    raise "#{code}: missing keys #{missing.inspect}" unless missing.empty?
    raise "#{code}: unexpected keys #{extra.inspect}" unless extra.empty?
  end
end

def sitemap
  lastmod = last_modified_date
  lines = [
    '<?xml version="1.0" encoding="UTF-8"?>',
    '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:xhtml="http://www.w3.org/1999/xhtml">'
  ]

  LOCALES.each do |locale|
    lines << '  <url>'
    lines << "    <loc>#{locale[:url]}</loc>"
    lines << "    <lastmod>#{lastmod}</lastmod>"
    lines << '    <changefreq>monthly</changefreq>'
    lines << "    <priority>#{locale[:code] == 'en' ? '1.0' : '0.9'}</priority>"
    LOCALES.each do |alternate|
      lines << %(    <xhtml:link rel="alternate" hreflang="#{alternate[:html_lang]}" href="#{alternate[:url]}"/>)
    end
    lines << %(    <xhtml:link rel="alternate" hreflang="x-default" href="#{LOCALES.first[:url]}"/>)
    lines << '  </url>'
  end

  lines << '</urlset>'
  lines.join("\n") + "\n"
end

# Uses the last commit date so rebuilding in CI is deterministic.
def last_modified_date
  date = `git -C "#{ROOT}" log -1 --format=%cs 2>/dev/null`.strip
  date.empty? ? Time.now.utc.strftime('%Y-%m-%d') : date
end

def write(path, content)
  FileUtils.mkdir_p(File.dirname(path))
  File.write(path, content)
  puts "wrote #{path.delete_prefix("#{ROOT}/")}"
end

translations = load_translations
validate_translations!(translations)

LOCALES.each do |locale|
  html = Page.new(locale, LOCALES, translations.fetch(locale[:code])).render
  raise "unrendered ERB output for #{locale[:code]}" if html.include?('<%')

  write(File.join(OUTPUT_DIR, locale[:dir], 'index.html'), html)
end

write(File.join(OUTPUT_DIR, 'sitemap.xml'), sitemap)
