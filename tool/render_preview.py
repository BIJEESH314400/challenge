import sys, numpy as np, trimesh, matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from mpl_toolkits.mplot3d.art3d import Poly3DCollection

scene = trimesh.load(sys.argv[1])
elev, azim = float(sys.argv[3]), float(sys.argv[4])
light = np.array([0.4, 0.8, 0.6]); light /= np.linalg.norm(light)
all_pts, all_fc, labels = [], [], []
for name, geom in scene.geometry.items():
    if name == "Room_Walls" and len(sys.argv) > 5:  # optional: hide walls
        continue
    tri = geom.vertices[geom.faces]
    col = geom.visual.face_colors[:, :3] / 255.0
    shade = 0.45 + 0.55 * np.clip(geom.face_normals @ light, 0, 1)
    all_pts.append(tri[:, :, [0, 2, 1]])
    all_fc.append(np.clip(col * shade[:, None], 0, 1))
    if name.startswith("EngineRoom_"):
        b = geom.bounds
        labels.append((name.replace("EngineRoom_", ""), (b[0][0]+b[1][0])/2, (b[0][2]+b[1][2])/2, b[1][1]+0.8))
pts = np.concatenate(all_pts); fc = np.concatenate(all_fc)
fig = plt.figure(figsize=(14, 8), dpi=110)
ax = fig.add_subplot(111, projection="3d", computed_zorder=False)
ax.add_collection3d(Poly3DCollection(pts, facecolors=fc, edgecolors="none", zorder=1))
for t, x, z, y in labels:
    ax.text(x, z, y, t, fontsize=7.5, color="#0B1620", ha="center", zorder=5,
            bbox=dict(boxstyle="round,pad=0.25", fc="white", ec="#38BDF8", lw=0.8, alpha=0.95))
ax.set_xlim(-16, 16); ax.set_ylim(-9, 9); ax.set_zlim(0, 9)
ax.set_box_aspect((32, 18, 9))
ax.view_init(elev=elev, azim=azim)
ax.set_axis_off()
plt.tight_layout()
plt.savefig(sys.argv[2], bbox_inches="tight", facecolor="#0B1620")
