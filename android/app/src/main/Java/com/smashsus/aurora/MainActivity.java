package com.smashsus.aurora;

import android.app.Activity;
import android.content.ClipData;
import android.content.Intent;
import android.database.Cursor;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.net.Uri;
import android.os.Bundle;
import android.provider.OpenableColumns;
import android.view.View;
import android.widget.*;
import org.json.*;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.util.Locale;
import java.util.concurrent.*;

/** Read-only Storage Access Framework client. No storage permission or file URI required. */
public final class MainActivity extends Activity {
    public static native String preview(String path);
    private static final boolean HAS_CORE;
    static {
        boolean loaded = false;
        try { System.loadLibrary("aurora_android"); loaded = true; } catch (UnsatisfiedLinkError ignored) { }
        HAS_CORE = loaded;
    }

    private static final int PICK = 74, FG = 0xfff3fbff, MUTED = 0xffbfccdc, MINT = 0xff8be7cf;
    private static final int TABLE_BYTES = 8 * 1024 * 1024, SOURCE_CHARS = 65536, PAGE = 10;
    private static final String[][] TYPES = {
        {"Pages", "pdf", "application/pdf", "doc", "application/msword", "docx", "application/vnd.openxmlformats-officedocument.wordprocessingml.document"},
        {"Tables", "csv", "text/csv", "xls", "application/vnd.ms-excel", "xlsx", "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"},
        {"Source", "tex", "application/x-tex"}, {"Cinema", "mp4", "video/mp4", "mov", "video/quicktime", "m4v", "video/x-m4v"},
        {"Sound", "mp3", "audio/mpeg"}
    };
    private final ExecutorService worker = Executors.newSingleThreadExecutor();
    private Future<?> task;
    private int generation;
    private LinearLayout body;
    private Uri selected;
    private boolean sample;

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        if (getActionBar() != null) getActionBar().hide();
        getWindow().setStatusBarColor(0xff14303d);
        getWindow().setNavigationBarColor(0xff121321);
        Uri uri = state == null ? null : state.getParcelable("document");
        if (state != null && state.getBoolean("sample")) open(null);
        else if (uri != null && "content".equals(uri.getScheme())) open(uri);
        else home();
    }
    @Override protected void onSaveInstanceState(Bundle out) {
        super.onSaveInstanceState(out); out.putParcelable("document", selected); out.putBoolean("sample", sample);
    }
    private void cancel() { generation++; if (task != null) task.cancel(true); }
    @Override protected void onDestroy() { cancel(); worker.shutdownNow(); super.onDestroy(); }
    @Override public void onBackPressed() { if (sample || selected != null) home(); else super.onBackPressed(); }

    private int dp(int v) { return Math.round(getResources().getDisplayMetrics().density * v); }
    private GradientDrawable surface(int a, int b, int radius) {
        GradientDrawable g = new GradientDrawable(GradientDrawable.Orientation.TL_BR, new int[]{a,b});
        g.setCornerRadius(dp(radius)); if (radius > 0) g.setStroke(dp(1), 0x4093d6cf); return g;
    }
    private void screen() {
        ScrollView scroll = new ScrollView(this); scroll.setFillViewport(true); scroll.setFitsSystemWindows(true);
        scroll.setBackground(surface(0xff173f49, 0xff181529, 0));
        body = column(); body.setPadding(dp(20),dp(22),dp(20),dp(28)); scroll.addView(body); setContentView(scroll);
    }
    private LinearLayout column() { LinearLayout l = new LinearLayout(this); l.setOrientation(LinearLayout.VERTICAL); return l; }
    private LinearLayout panel() {
        LinearLayout p = column(); p.setPadding(dp(16),dp(14),dp(16),dp(14));
        p.setBackground(surface(0x992e5562,0xbb24273d,19));
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-1,-2); lp.topMargin = dp(12); body.addView(p,lp); return p;
    }
    private TextView label(LinearLayout p, String s, int size, int color) {
        TextView v = new TextView(this); v.setText(s); v.setTextSize(size); v.setTextColor(color);
        v.setPadding(0,dp(3),0,dp(5)); if (size >= 20) v.setTypeface(Typeface.DEFAULT,Typeface.BOLD); p.addView(v); return v;
    }
    private Button action(LinearLayout p, String text, Runnable click) {
        Button b = new Button(this); b.setAllCaps(false); b.setText(text); b.setTextColor(0xff102e32);
        b.setBackgroundTintList(android.content.res.ColorStateList.valueOf(MINT)); b.setMinHeight(dp(48));
        b.setOnClickListener(v -> click.run()); p.addView(b); return b;
    }
    private void home() {
        cancel(); selected = null; sample = false; screen(); label(body,"◎   FILE OBSERVATORY",13,MINT); label(body,"Aurora",38,FG);
        LinearLayout hero = panel(); label(hero,"Open a file",24,FG); label(hero,"Read a paper, inspect a dataset, or play a recording.",16,MUTED);
        action(hero,"Browse files",() -> pick(null)); label(body,"Format lenses",22,FG);
        for (String[] group : TYPES) {
            StringBuilder exts = new StringBuilder(); for (int i=1;i<group.length;i+=2) { if (i>1) exts.append("  ·  "); exts.append(group[i].toUpperCase(Locale.ROOT)); }
            LinearLayout p = panel(); label(p,group[0],20,FG); label(p,exts.toString(),13,MINT);
            p.setContentDescription("Browse " + group[0] + ": " + exts); p.setFocusable(true); p.setOnClickListener(v -> pick(group));
        }
        action(body,"Explore the night-sky sample CSV",() -> open(null));
    }
    private void pick(String[] group) {
        Intent i = new Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*");
        if (group != null) {
            java.util.ArrayList<String> m = new java.util.ArrayList<>(); for (int n=2;n<group.length;n+=2) m.add(group[n]);
            if (group == TYPES[2]) { m.add("text/plain"); m.add("text/x-tex"); m.add("application/x-latex"); }
            if (group == TYPES[1]) { m.add("application/csv"); m.add("text/comma-separated-values"); }
            i.putExtra(Intent.EXTRA_MIME_TYPES,m.toArray(new String[0]));
        }
        try { startActivityForResult(i,PICK); } catch (android.content.ActivityNotFoundException e) { toast("No document picker installed."); }
    }
    @Override protected void onActivityResult(int request, int result, Intent data) {
        super.onActivityResult(request,result,data);
        if (request != PICK || result != RESULT_OK) return;
        Uri uri = data == null ? null : data.getData();
        if (uri == null || !"content".equals(uri.getScheme())) { toast("Choose a file from a document provider."); return; }
        open(uri);
    }
    private void toast(String s) { Toast.makeText(this,s,Toast.LENGTH_LONG).show(); }
    private static final class Document {
        String name="Selected file", ext="", mime="", source, message;
        long size=-1; boolean clipped; JSONObject table;
    }
    private static String shortText(String s,int max) { return s.length()<=max ? s : s.substring(0,max-1)+"…"; }
    private void identify(Uri uri, Document d) {
        String type = getContentResolver().getType(uri);
        try (Cursor c=getContentResolver().query(uri,new String[]{OpenableColumns.DISPLAY_NAME,OpenableColumns.SIZE},null,null,null)) {
            if (c!=null && c.moveToFirst()) {
                int n=c.getColumnIndex(OpenableColumns.DISPLAY_NAME), z=c.getColumnIndex(OpenableColumns.SIZE);
                if (n>=0 && !c.isNull(n)) d.name=c.getString(n); if (z>=0 && !c.isNull(z)) d.size=c.getLong(z);
            }
        }
        int dot=d.name.lastIndexOf('.'); String suffix=dot<0 ? "" : d.name.substring(dot+1).toLowerCase(Locale.ROOT);
        d.name=shortText(d.name.replaceAll("[\\p{Cc}\\p{Cf}]","�"),180);
        for (String[] group:TYPES) for (int i=1;i<group.length;i+=2) {
            if (suffix.equals(group[i]) || (suffix.isEmpty() && group[i+1].equalsIgnoreCase(type))) {
                d.ext=group[i]; d.mime=group[i+1]; return;
            }
        }
    }
    private void open(Uri uri) {
        cancel(); final int ticket=generation; selected=uri; sample=uri==null; screen(); action(body,"‹  Dashboard",this::home);
        label(panel(),"Reading file…",20,FG);
        task=worker.submit(() -> {
            Document d=new Document();
            try {
                if (uri==null) { d.name="Night sky.csv"; d.ext="csv"; d.mime="text/csv"; } else identify(uri,d);
                switch (d.ext) {
                    case "csv": case "xls": case "xlsx": loadTable(uri,d); break;
                    case "tex": readSource(uri,d); break;
                    case "": d.message="This format has no preview. No content was executed or sent to another app."; break;
                    default: d.message="Choose an installed viewer to open this file. Aurora grants read access only.";
                }
            } catch (Exception | UnsatisfiedLinkError e) { d.message=e.getLocalizedMessage(); if (d.message==null) d.message="The file could not be read."; }
            runOnUiThread(() -> { if (ticket==generation && !isFinishing()) show(d,0); });
        });
    }
    private InputStream input(Uri uri) throws IOException {
        InputStream in=getContentResolver().openInputStream(uri); if (in==null) throw new IOException("Provider could not open the file."); return in;
    }
    private void loadTable(Uri uri, Document d) throws Exception {
        if (!HAS_CORE) throw new IOException("The native table reader is not installed for this device.");
        if (d.size>TABLE_BYTES) throw new IOException("Table exceeds the 8 MiB local preview limit.");
        // Only the allowlisted suffix is used. Provider-controlled names are never filesystem paths.
        File tmp=File.createTempFile("aurora-","."+d.ext,getCacheDir());
        try {
            try (InputStream in=uri!=null ? input(uri) : new ByteArrayInputStream(("Object,Constellation,Type\nVega,Lyra,Star\nRing Nebula,Lyra,Planetary nebula\nM31,Andromeda,Spiral galaxy\nAlbireo,Cygnus,Double star\n").getBytes(StandardCharsets.UTF_8)); OutputStream out=new FileOutputStream(tmp)) {
                int total=0,n; byte[] buf=new byte[16384];
                while ((n=in.read(buf))!=-1) { if (Thread.currentThread().isInterrupted()) throw new InterruptedIOException(); total+=n; if (total>TABLE_BYTES) throw new IOException("Table exceeds the 8 MiB local preview limit."); out.write(buf,0,n); }
            }
            if (Thread.currentThread().isInterrupted()) throw new InterruptedIOException();
            String json=preview(tmp.getAbsolutePath()); if (json==null) throw new IOException("The table reader returned no preview.");
            JSONObject table=new JSONObject(json); if (!table.isNull("error")) throw new IOException(table.getString("error"));
            table.getJSONArray("rows"); d.table=table;
        } finally { if (!tmp.delete()) android.util.Log.w("Aurora","Could not remove cached preview"); }
    }
    private void readSource(Uri uri,Document d) throws IOException {
        try (Reader r=new InputStreamReader(input(uri),StandardCharsets.UTF_8.newDecoder())) {
            char[] chars=new char[SOURCE_CHARS+1]; int length=0,n;
            while (length<chars.length && (n=r.read(chars,length,chars.length-length))!=-1) { if (Thread.currentThread().isInterrupted()) throw new InterruptedIOException(); length+=n; }
            d.clipped=length>SOURCE_CHARS; d.source=new String(chars,0,Math.min(length,SOURCE_CHARS));
        }
    }
    private void show(Document d,int start) {
        screen(); action(body,"‹  Dashboard",this::home); LinearLayout p=panel(); label(p,"FILE INSPECTOR",13,MINT);
        label(p,d.name,24,FG); label(p,(d.ext.isEmpty()?"Unknown format":d.ext.toUpperCase(Locale.ROOT))+(d.size>=0?"  ·  "+android.text.format.Formatter.formatShortFileSize(this,d.size):""),14,MUTED);
        if (d.message!=null) label(p,shortText(d.message,500),16,FG);
        if (d.source!=null) {
            label(p,d.clipped?"Source · first 65,536 characters":"Source · UTF-8",14,MINT);
            TextView t=label(p,d.source.isEmpty()?"Empty source file":d.source,15,FG); t.setTypeface(Typeface.MONOSPACE); t.setTextIsSelectable(true);
        }
        if (d.table!=null) showRows(d,start);
        if (selected!=null && !d.mime.isEmpty()) action(body,"Open in another app…",() -> external(selected,d.mime));
    }
    private void showRows(Document d,int start) {
        JSONArray rows=d.table.optJSONArray("rows"); int total=rows.length(), end=Math.min(total,start+PAGE);
        LinearLayout p=panel(); label(p,"csv".equals(d.ext)?"Table preview":"Sheet: "+shortText(d.table.optString("title"),100),20,FG);
        if (d.table.optBoolean("truncated")) label(p,"Partial table · up to 100 rows and 32 columns",14,MINT);
        if (total==0) { label(p,"No rows in this table.",16,MUTED); return; }
        label(p,"Rows "+(start+1)+"–"+end+" of "+total+"  ·  Swipe across for columns",14,MUTED);
        HorizontalScrollView across=new HorizontalScrollView(this); LinearLayout grid=column(); across.addView(grid); p.addView(across);
        for (int i=start;i<end;i++) {
            LinearLayout row=new LinearLayout(this); row.setBackgroundColor((i&1)==0?0x33213949:0x332d535c); grid.addView(row);
            JSONArray cells=rows.optJSONArray(i); if (cells==null) continue;
            for (int j=0;j<cells.length();j++) {
                TextView cell=label(row,shortText(cells.optString(j),320),14,i==0?MINT:FG); cell.setWidth(dp(140)); cell.setMaxLines(4);
                cell.setEllipsize(android.text.TextUtils.TruncateAt.END); cell.setPadding(dp(8),dp(8),dp(8),dp(8)); cell.setTextIsSelectable(true);
            }
        }
        if (start>0) action(p,"Previous rows",() -> show(d,start-PAGE)); if (end<total) action(p,"Next rows",() -> show(d,end));
    }
    private void external(Uri uri,String mime) {
        Intent view=new Intent(Intent.ACTION_VIEW).setDataAndType(uri,mime).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
        view.setClipData(ClipData.newRawUri("Selected document",uri));
        try { startActivity(Intent.createChooser(view,"Open read-only with")); }
        catch (android.content.ActivityNotFoundException | SecurityException e) { toast("No available viewer could open this file."); }
    }
          }
          
