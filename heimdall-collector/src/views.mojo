"""views — HTML fragment renderers for the heimdall dashboard. Pure db->String;
the collector wires them to routes. Tailwind utility classes live in these
string literals; the Tailwind JIT (@source ../src/*.mojo) scans this file."""

from sqlite import Db
from querydash import sort_column, sort_dir


def _html_escape(s: String) -> String:
    var out = String()
    var b = s.as_bytes()
    for i in range(len(b)):
        var c = Int(b[i])
        if c == 38:
            out += "&amp;"
        elif c == 60:
            out += "&lt;"
        elif c == 62:
            out += "&gt;"
        else:
            out += chr(c)
    return out^


def _truncate(s: String, n: Int) -> String:
    if s.byte_length() <= n:
        return s
    return String(s[byte=0:n]) + "..."


def render_proc_table(db: Db, host_id: String, q: String, sort: String) raises -> String:
    """Process <table> for a host: latest snapshot, optional comm/cmdline filter,
    whitelisted sort (DESC). q is a BOUND parameter; sort is whitelisted."""
    var col = sort_column(sort)
    var dir = sort_dir(sort)
    var html = String("<table class='w-full text-sm'>")
    html += "<thead><tr class='text-left text-slate-400'>"
    html += "<th class='px-2 py-1'>pid</th><th class='px-2 py-1'>uid</th>"
    html += "<th class='px-2 py-1'>comm</th><th class='px-2 py-1'>RSS KB</th>"
    html += "<th class='px-2 py-1'>cmdline</th></tr></thead><tbody>"

    var sql = String("SELECT pid, uid, comm, rss_kb, cmdline FROM process_samples ")
    sql += "WHERE host_id=? AND ts=(SELECT max(ts) FROM process_samples WHERE host_id=?) "
    if q.byte_length() > 0:
        sql += "AND (comm LIKE ? OR cmdline LIKE ?) "
    sql += "ORDER BY " + col + " " + dir + " LIMIT 100;"

    var s = db.prepare(sql)
    s.bind_text(1, host_id)
    s.bind_text(2, host_id)
    if q.byte_length() > 0:
        var like = String("%") + q + "%"
        s.bind_text(3, like)
        s.bind_text(4, like)
    while s.step():
        html += "<tr class='border-t border-slate-800'>"
        html += "<td class='px-2 py-1'>" + String(s.col_int(0)) + "</td>"
        html += "<td class='px-2 py-1'>" + String(s.col_int(1)) + "</td>"
        html += "<td class='px-2 py-1 text-indigo-300'>" + _html_escape(s.col_text(2)) + "</td>"
        html += "<td class='px-2 py-1 text-right'>" + String(s.col_int(3)) + "</td>"
        html += "<td class='px-2 py-1 text-slate-400'>" + _html_escape(_truncate(s.col_text(4), 90)) + "</td>"
        html += "</tr>"
    s.finalize()
    html += "</tbody></table>"
    return html


def _q1_one(db: Db, sql: String, host_id: String) raises -> Int:
    """Run a count query with ONE host_id placeholder."""
    var s = db.prepare(sql)
    s.bind_text(1, host_id)
    var n = 0
    if s.step():
        n = s.col_int(0)
    s.finalize()
    return n


def _count_latest(db: Db, host_id: String, table: String, extra: String) raises -> Int:
    """Count rows for a host in its latest snapshot. `table` and `extra` are
    code-controlled constants (never user input), so string-built SQL is safe;
    host_id is bound twice (outer WHERE + the max(ts) subquery)."""
    var sql = String("SELECT count(*) FROM ") + table
    sql += " WHERE host_id=? AND ts=(SELECT max(ts) FROM " + table + " WHERE host_id=?)" + extra + ";"
    var s = db.prepare(sql)
    s.bind_text(1, host_id)
    s.bind_text(2, host_id)
    var n = 0
    if s.step():
        n = s.col_int(0)
    s.finalize()
    return n


def render_conn_table(db: Db, host_id: String) raises -> String:
    var html = String("<table class='w-full text-sm'><thead><tr class='text-left text-slate-400'>")
    html += "<th class='px-2 py-1'>proto</th><th class='px-2 py-1'>local address</th></tr></thead><tbody>"
    var s = db.prepare(String(
        "SELECT proto, laddr, lport FROM conn_samples "
        "WHERE host_id=? AND ts=(SELECT max(ts) FROM conn_samples WHERE host_id=?) "
        "AND state='LISTEN' ORDER BY lport;"))
    s.bind_text(1, host_id)
    s.bind_text(2, host_id)
    while s.step():
        html += "<tr class='border-t border-slate-800'><td class='px-2 py-1'>" + _html_escape(s.col_text(0))
        html += "</td><td class='px-2 py-1 text-emerald-300'>" + _html_escape(s.col_text(1)) + ":" + String(s.col_int(2)) + "</td></tr>"
    s.finalize()
    html += "</tbody></table>"
    return html


def render_hits_table(db: Db, host_id: String, severity: String) raises -> String:
    var html = String("<table id='hitstable' class='w-full text-sm'><thead><tr class='text-left text-slate-400'>")
    html += "<th class='px-2 py-1'>severity</th><th class='px-2 py-1'>pattern</th><th class='px-2 py-1'>matched</th></tr></thead><tbody>"
    var sql = String("SELECT severity, pattern, matched FROM watchlist_hits WHERE host_id=? ")
    if severity.byte_length() > 0:
        sql += "AND severity=? "
    sql += "ORDER BY id DESC LIMIT 50;"
    var s = db.prepare(sql)
    s.bind_text(1, host_id)
    if severity.byte_length() > 0:
        s.bind_text(2, severity)
    while s.step():
        html += "<tr class='border-t border-slate-800'><td class='px-2 py-1 text-rose-400'>" + _html_escape(s.col_text(0))
        html += "</td><td class='px-2 py-1'>" + _html_escape(s.col_text(1))
        html += "</td><td class='px-2 py-1 text-slate-400'>" + _html_escape(s.col_text(2)) + "</td></tr>"
    s.finalize()
    html += "</tbody></table>"
    return html


def render_fleet(db: Db) raises -> String:
    """Grid of host cards. The grid div self-polls /fleet every 10s (swapping
    itself outerHTML), so it refreshes while shown and stops once the user drills
    into a host. Each card hx-get's its detail into #main."""
    var html = String("<div class='grid grid-cols-1 md:grid-cols-3 gap-4' hx-get='/fleet' hx-trigger='every 10s' hx-swap='outerHTML'>")
    var hs = db.prepare(String("SELECT host_id, last_seen FROM hosts ORDER BY last_seen DESC;"))
    var hids = List[String]()
    var seens = List[Int]()
    while hs.step():
        hids.append(hs.col_text(0))
        seens.append(hs.col_int(1))
    hs.finalize()
    for i in range(len(hids)):
        var hid = hids[i]
        var seen = seens[i]
        var nprocs = _count_latest(db, hid, String("process_samples"), String(""))
        var nlisten = _count_latest(db, hid, String("conn_samples"), String(" AND state='LISTEN'"))
        var nhits = _q1_one(db, String("SELECT count(*) FROM watchlist_hits WHERE host_id=?"), hid)
        html += "<a href='#' hx-get='/host/" + hid + "' hx-target='#main' hx-swap='innerHTML' "
        html += "class='block rounded-lg bg-slate-800 hover:bg-slate-700 p-4 no-underline text-slate-100'>"
        html += "<div class='font-semibold text-indigo-300 break-all'>" + _html_escape(hid) + "</div>"
        html += "<div class='text-xs text-slate-400 mt-1'>last seen: " + String(seen) + "</div>"
        html += "<div class='text-sm mt-2'>procs: " + String(nprocs) + " &middot; listening: " + String(nlisten) + "</div>"
        if nhits > 0:
            html += "<div class='mt-2 inline-block rounded bg-rose-600 text-white text-xs px-2 py-1'>" + String(nhits) + " hit(s)</div>"
        else:
            html += "<div class='mt-2 inline-block rounded bg-emerald-700 text-white text-xs px-2 py-1'>clean</div>"
        html += "</a>"
    html += "</div>"
    return html


def render_host_detail(db: Db, host_id: String) raises -> String:
    var exists = _q1_one(db, String("SELECT count(*) FROM hosts WHERE host_id=?"), host_id)
    if exists == 0:
        return String("<div class='text-rose-400'>host not found: ") + _html_escape(host_id) + "</div>"
    var html = String("<div><a href='#' hx-get='/fleet' hx-target='#main' hx-swap='innerHTML' class='text-indigo-400'>&larr; back to fleet</a>")
    html += "<h2 class='text-xl text-violet-300 mt-2 break-all'>" + _html_escape(host_id) + "</h2>"
    html += "<h3 class='text-slate-300 mt-4'>processes</h3>"
    html += "<input id='procsearch' name='q' placeholder='filter by comm/cmdline' "
    html += "class='bg-slate-900 border border-slate-700 rounded px-2 py-1 text-sm w-72 mb-2' "
    html += "hx-get='/host/" + host_id + "/procs' hx-target='#proctable' hx-trigger='keyup changed delay:300ms' hx-include='#procsearch'>"
    html += " <a href='#' class='text-xs text-slate-400' hx-get='/host/" + host_id + "/procs?sort=rss' hx-target='#proctable' hx-include='#procsearch'>sort RSS</a>"
    html += " <a href='#' class='text-xs text-slate-400' hx-get='/host/" + host_id + "/procs?sort=comm' hx-target='#proctable' hx-include='#procsearch'>sort name</a>"
    html += "<div id='proctable' hx-get='/host/" + host_id + "/procs' hx-trigger='every 10s' hx-include='#procsearch'>"
    html += render_proc_table(db, host_id, String(""), String("rss"))
    html += "</div>"
    html += "<h3 class='text-slate-300 mt-4'>listening sockets</h3>"
    html += render_conn_table(db, host_id)
    html += "<h3 class='text-slate-300 mt-4'>watchlist hits</h3>"
    html += "<div class='mb-2 text-xs'>"
    html += "<a href='#' class='text-slate-400 mr-2' hx-get='/host/" + host_id + "/hits' hx-target='#hitstable'>all</a>"
    html += "<a href='#' class='text-rose-400 mr-2' hx-get='/host/" + host_id + "/hits?severity=high' hx-target='#hitstable'>high</a>"
    html += "<a href='#' class='text-amber-400' hx-get='/host/" + host_id + "/hits?severity=medium' hx-target='#hitstable'>medium</a></div>"
    html += render_hits_table(db, host_id, String(""))
    html += "</div>"
    return html


def render_page(db: Db) raises -> String:
    var html = String("<!doctype html><html><head><title>heimdall</title>")
    html += "<link rel='stylesheet' href='/static/app.css'>"
    html += "<script src='/static/htmx.min.js'></script></head>"
    html += "<body class='bg-slate-950 text-slate-100 font-mono p-6'>"
    html += "<h1 class='text-2xl text-violet-400 mb-4'>heimdall monitor</h1>"
    html += "<div id='main' hx-get='/fleet' hx-trigger='load' hx-swap='innerHTML'>"
    html += render_fleet(db)
    html += "</div></body></html>"
    return html
