/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

/// 抖音隐藏 WebView 页面脚本，逐段对应 Kotlin `DouyinParser` 里的同名常量。
library;

/// 文档开始前注入：把页面自己发出的作品详情响应存到 `window.__yunxAwemeDetail`。
const String douyinXhrDetailHookJs = r'''
(function () {
  try {
    if (window.__yunxDetailHookInstalled) return;
    window.__yunxDetailHookInstalled = true;
    var rawOpen = XMLHttpRequest.prototype.open;
    var rawSend = XMLHttpRequest.prototype.send;
    XMLHttpRequest.prototype.open = function (method, url) {
      try { this.__yunxUrl = String(url || ''); } catch (e) { this.__yunxUrl = ''; }
      return rawOpen.apply(this, arguments);
    };
    XMLHttpRequest.prototype.send = function () {
      var xhr = this;
      try {
        xhr.addEventListener('load', function () {
          try {
            var url = xhr.__yunxUrl || '';
            if (url.indexOf('aweme/v1/web/aweme/detail') < 0) return;
            if (xhr.status !== 200) return;
            var text = '';
            try { text = xhr.responseText || ''; } catch (e) { text = ''; }
            if (!text) {
              try {
                var r = xhr.response;
                if (r) text = (typeof r === 'string') ? r : JSON.stringify(r);
              } catch (e) { text = ''; }
            }
            if (text) window.__yunxAwemeDetail = text;
          } catch (e) {}
        });
      } catch (e) {}
      return rawSend.apply(this, arguments);
    };
  } catch (e) {}
})()
''';

/// 就绪判断：优先等详情 XHR；DOM 图集则等作品图数量稳定 1.5 秒。
const String douyinReadyCheckJs = r'''
(function () {
  var raw = window.__yunxAwemeDetail;
  if (typeof raw === 'string' && raw.length > 0) return 'true';
  var now = Date.now();
  var unique = [];
  var imgs = document.querySelectorAll('img');
  for (var i = 0; i < imgs.length; i++) {
    var src = imgs[i].src || '';
    if (!isWorkImage(src)) continue;
    if (unique.indexOf(src) < 0) unique.push(src);
  }
  if (unique.length > 0) {
    if (!window.__yunxDomFirstSeenAt) {
      window.__yunxDomFirstSeenAt = now;
      window.__yunxDomLastCount = unique.length;
      window.__yunxDomStableSince = now;
      window.__yunxDomTimeline = [];
    } else if (unique.length !== window.__yunxDomLastCount) {
      window.__yunxDomLastCount = unique.length;
      window.__yunxDomStableSince = now;
    }
    window.__yunxDomTimeline.push((now - window.__yunxDomFirstSeenAt) + ':' + unique.length);
    if (now - window.__yunxDomStableSince >= 1500 || now - window.__yunxDomFirstSeenAt >= 8000) {
      return 'true';
    }
  }
  return 'false';
  function isWorkImage(s) {
    if (!s || s.indexOf('douyinpic.com') < 0) return false;
    if (s.indexOf('WEBPC_RELATED') >= 0) return false;
    return s.indexOf('biz_tag=aweme_images') >= 0 || s.indexOf('tplv-dy-aweme-images') >= 0;
  }
})()
''';

/// 取数：SSR / XHR / DOM 三个数据源依次尝试，图片与动图资源成对产出。
const String douyinExtractJs = r'''
(function () {
  try {
    function firstUrl(node) {
      if (!node) return '';
      var list = node.url_list || node.urlList || null;
      if (list && list.length) return String(list[0] || '');
      return '';
    }

    function motionUrl(item) {
      if (!item) return '';
      var v = item.video;
      if (!v) return '';
      var direct = firstUrl(v.playAddr) || firstUrl(v.play_addr)
          || firstUrl(v.playApi) || firstUrl(v.play_addr_h264)
          || firstUrl(v.downloadAddr) || firstUrl(v.download_addr);
      if (direct) return direct;
      var list = v.playAddr || v.play_addr || null;
      if (list && list.length) {
        var first = list[0];
        if (first) return String(first.src || first.url || '');
      }
      return '';
    }

    function hookDetail() {
      var raw = window.__yunxAwemeDetail || '';
      if (!raw) return null;
      try {
        var root = JSON.parse(raw);
        return root.aweme_detail || root.awemeDetail || (root.data && root.data.aweme_detail) || null;
      } catch (e) { return null; }
    }

    function readSsrDetail() {
      var node = document.querySelector('#RENDER_DATA');
      if (node && node.textContent) {
        try {
          var app = JSON.parse(decodeURIComponent(node.textContent)).app;
          if (app && app.videoDetail) return app.videoDetail;
        } catch (e) {}
      }
      try {
        var ssr = window.SSR_RENDER_DATA;
        if (ssr && ssr.app && ssr.app.videoDetail) return ssr.app.videoDetail;
      } catch (e) {}
      return null;
    }

    function imagesFrom(node) {
      if (!node || !node.length) return null;
      var list = [];
      var mlist = [];
      for (var i = 0; i < node.length; i++) {
        var item = node[i];
        var u = firstUrl(item);
        if (!u && item.display_image) u = firstUrl(item.display_image);
        if (!u && item.owner_watermark_image) u = firstUrl(item.owner_watermark_image);
        if (u) {
          list.push(u);
          mlist.push(motionUrl(item));
        }
      }
      if (!list.length) return null;
      return { images: list, motions: mlist };
    }

    function videoSrcOf(video) {
      if (!video) return '';
      var src = video.currentSrc || video.src || '';
      if (!src) src = video.getAttribute('src') || '';
      if (!src) {
        var source = video.querySelector('source');
        if (source) src = source.src || source.getAttribute('src') || '';
      }
      return src;
    }

    function domMotionUrl(img) {
      var slide = img.closest ? img.closest('[class*="dySwiperSlide"], [class*="swiper-slide"]') : null;
      if (!slide) return '';
      var videos = slide.querySelectorAll('video');
      var fallback = '';
      for (var i = 0; i < videos.length; i++) {
        var src = videoSrcOf(videos[i]);
        if (!src) continue;
        if (src.indexOf('douyinvod.com') >= 0 && src.indexOf('/video/tos/') >= 0) return src;
        if (!fallback && src.indexOf('douyinstatic.com') < 0) fallback = src;
      }
      return fallback;
    }

    function domWorkImages() {
      var seen = [];
      var images = [];
      var motions = [];
      var all = document.querySelectorAll('img');
      for (var i = 0; i < all.length; i++) {
        var src = all[i].src || '';
        if (src.indexOf('douyinpic') < 0) continue;
        if (src.indexOf('WEBPC_RELATED') >= 0) continue;
        var isWork = src.indexOf('biz_tag=aweme_images') >= 0 || src.indexOf('tplv-dy-aweme-images') >= 0;
        if (!isWork || seen.indexOf(src) >= 0) continue;
        seen.push(src);
        images.push(src);
        motions.push(domMotionUrl(all[i]));
      }
      return images.length ? { images: images, motions: motions } : null;
    }

    var hooked = hookDetail();
    var ssr = readSsrDetail();

    var images = [];
    var motions = [];
    var picked = imagesFrom(ssr && ssr.images);
    if (!picked) picked = imagesFrom(hooked && hooked.images);
    if (!picked) picked = imagesFrom(hooked && hooked.image_post_info && hooked.image_post_info.images);
    if (picked) {
      images = picked.images;
      motions = picked.motions;
    } else {
      var domPicked = domWorkImages();
      if (domPicked) {
        images = domPicked.images;
        motions = domPicked.motions;
      }
    }

    var v = (hooked && hooked.video) || (ssr && ssr.video) || null;
    var video = '';
    if (v) {
      video = firstUrl(v.play_addr) || firstUrl(v.playAddr) || firstUrl(v.play_addr_h264);
      if (!video && v.bit_rate && v.bit_rate.length) {
        for (var i = 0; i < v.bit_rate.length; i++) {
          var candidate = firstUrl(v.bit_rate[i].play_addr);
          if (candidate) { video = candidate; break; }
        }
      }
      video = video.replace('/playwm/', '/play/');
    }

    var d = hooked || ssr;
    var author = '';
    if (d && d.author) author = d.author.nickname || d.author.unique_id || '';
    if (!author && d && d.authorInfo) author = d.authorInfo.nickname || d.authorInfo.nickName || '';
    var uid = '';
    if (d && d.author && d.author.uid) uid = String(d.author.uid);
    if (!uid && d && d.authorInfo && d.authorInfo.uid) uid = String(d.authorInfo.uid);
    var createTime = 0;
    if (d) createTime = d.createTime || d.create_time || 0;

    var title = (d && d.desc) || '';
    if (!title) {
      var pageTitle = document.title || '';
      var tail = pageTitle.lastIndexOf(' - 抖音');
      if (tail > 0) pageTitle = pageTitle.substring(0, tail);
      title = pageTitle;
    }

    return {
      title: title,
      desc: (d && d.desc) || '',
      author: author,
      uid: uid,
      createTime: createTime,
      video: video,
      images: images,
      motions: motions,
      cover: (v && (firstUrl(v.cover) || firstUrl(v.origin_cover))) || ''
    };
  } catch (e) {
    return { error: 'js: ' + e };
  }
})()
''';
