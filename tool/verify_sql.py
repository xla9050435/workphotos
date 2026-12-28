"""验证 photo_dao.dart 里手写 SQL 片段在真实 SQLite 上的行为。

只做纯 SQL 验证（不依赖 Flutter），用来兜住 drift CustomExpression 的裸
字符串：analyze 看不到 SQL 语义，写错了只会在运行时炸。
"""
import sqlite3

con = sqlite3.connect(":memory:")
cur = con.cursor()
cur.executescript(
    """
    CREATE TABLE photos (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      title TEXT, note TEXT, source_album TEXT,
      shot_at INTEGER, created_at INTEGER
    );
    CREATE TABLE categories (id INTEGER PRIMARY KEY, name TEXT, parent_id INTEGER);
    CREATE TABLE photo_category (
      photo_id INTEGER NOT NULL, category_id INTEGER NOT NULL,
      PRIMARY KEY (photo_id, category_id)
    );
    -- 分类树：1(根) -> 2,3 ; 2 -> 4 ; 5 是独立分类 ; 6 是环(6->7->6)
    INSERT INTO categories VALUES
      (1,'根',NULL),(2,'子A',1),(3,'子B',1),(4,'孙A1',2),(5,'独立',NULL),
      (6,'环A',7),(7,'环B',6);

    INSERT INTO photos (id,title,note,source_album,shot_at,created_at) VALUES
      (1,'海边日落',NULL,NULL,1000,1000),
      (2,'工作台',NULL,NULL,2000,2000),
      (3,'会议',NULL,NULL,3000,3000),
      (4,'产品图',NULL,NULL,4000,4000),
      (5,'合同',NULL,NULL,5000,5000);

    -- 照片1 只挂孙分类4；照片2 同时挂根1 和孙4（重复命中源）；
    -- 照片3 挂子2；照片4 挂独立5；照片5 挂环6
    INSERT INTO photo_category VALUES (1,4),(2,1),(2,4),(3,2),(4,5),(5,6);
    """
)

SUB = (
    "photos.id IN ("
    "SELECT pc.photo_id FROM photo_category pc WHERE pc.category_id IN ("
    "WITH RECURSIVE st(id) AS ("
    "SELECT {cid} "
    "UNION "
    "SELECT c.id FROM categories c JOIN st ON c.parent_id = st.id"
    ") SELECT id FROM st))"
)


def subtree(cid, limit=300):
    sql = (
        "SELECT photos.id, photos.title FROM photos "
        f"WHERE {SUB.format(cid=cid)} "
        "ORDER BY COALESCE(shots) DESC LIMIT ?"
    )
    sql = sql.replace("COALESCE(shots)", "COALESCE(shot_at, created_at)")
    return [r[0] for r in cur.execute(sql, (limit,))]


def any_cats(ids, limit=300):
    lst = ",".join(str(i) for i in ids)
    sql = (
        "SELECT photos.id FROM photos "
        "WHERE photos.id IN (SELECT pc.photo_id FROM photo_category pc "
        f"WHERE pc.category_id IN ({lst})) "
        "ORDER BY photos.id DESC LIMIT ?"
    )
    return [r[0] for r in cur.execute(sql, (limit,))]


checks = []


def check(name, got, want):
    ok = got == want
    checks.append((ok, name, got, want))


# 1) 根分类包含全部后代（1,2,4,3 → 照片1,2,3）
check("根分类子树含后代", sorted(subtree(1)), [1, 2, 3])
# 2) 叶子分类只返回自身
check("叶子分类只自身", sorted(subtree(4)), [1, 2])
# 3) 子分类包含自己的孙分类
check("子分类含孙", sorted(subtree(2)), [1, 2, 3])
# 4) 独立分类
check("独立分类", sorted(subtree(5)), [4])
# 5) 成环分类不无限递归（能返回即通过）
check("成环分类收敛", sorted(subtree(6)), [5])
# 6) 无照片的分类返回空
check("空分类", subtree(999), [])

# 7) 去重：照片2 同时挂 1 和 4，根子树里只能出现一次
rows = subtree(1)
check("重复关联被去重", rows.count(2), 1)

# 8) LIMIT 语义：limit=2 时必须真的拿到 2 张（旧 join 实现会先截断行再去重）
check("limit 作用于照片而非行", len(subtree(1, limit=2)), 2)

# 9) 搜索命中分类集合
check("分类集合命中", sorted(any_cats([4, 5])), [1, 2, 4])

# 10) 关键词 + 分类名联合（OR）不产生重复行
sql = (
    "SELECT photos.id FROM photos WHERE ("
    "photos.title LIKE '%合同%' OR "
    "photos.id IN (SELECT pc.photo_id FROM photo_category pc "
    "WHERE pc.category_id IN (4))) "
    "ORDER BY photos.id DESC LIMIT 300"
)
check("关键词 OR 分类不重复", [r[0] for r in cur.execute(sql)], [5, 2, 1])

print("=" * 58)
failed = 0
for ok, name, got, want in checks:
    print(f"{'PASS' if ok else 'FAIL'}  {name}: got={got} want={want}")
    if not ok:
        failed += 1
print("=" * 58)
print(f"{len(checks) - failed}/{len(checks)} passed")
raise SystemExit(1 if failed else 0)
